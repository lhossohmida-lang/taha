import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/providers/store_provider.dart';
import '../../../shared/services/queue_write.dart';
import '../domain/lottery_math.dart';

/// ما انتهى إليه السحب: الفائزون (قد تكون القائمة فارغة) وكل المشاركات.
class LotteryDraw {
  final String id;
  final List<LotteryWinner> winners;
  final List<LotteryEntry> entries;
  const LotteryDraw(this.winners, this.entries, {this.id = ''});

  /// أول فائز (أو `null` بلا مشاركين).
  LotteryWinner? get winner => winners.isEmpty ? null : winners.first;
}

final lotteryRepositoryProvider = Provider<LotteryRepository>((ref) {
  final storeId = ref.watch(storeIdProvider);
  return LotteryRepository(FirebaseFirestore.instance, storeId: storeId ?? '');
});

final lotteryProvider = StreamProvider<LotterySession>((ref) {
  return ref.watch(lotteryRepositoryProvider).watch();
});

/// القرعة في `stores/{storeId}/lottery/current`: وثيقة واحدة يقرؤها كل جهاز
/// للمحل (الحاسوب والهاتف)، فالوضع المفعّل واحد في المحل كله.
class LotteryRepository {
  final FirebaseFirestore _firestore;
  final String storeId;

  LotteryRepository(this._firestore, {required this.storeId});

  DocumentReference<Map<String, dynamic>> get _doc => _firestore
      .collection('stores')
      .doc(storeId)
      .collection('lottery')
      .doc('current');

  Stream<LotterySession> watch() {
    if (storeId.isEmpty) return Stream.value(LotterySession.idle);
    return _doc.snapshots().map((snap) => LotterySession.fromMap(snap.data()));
  }

  /// يشغّل وضع القرعة أو يوقفه. المشاركون والسحبات يبقون كما هم: الإيقاف
  /// يمنع فقط سؤال اسم الزبون عند البيع.
  Future<void> setActive(bool active) async {
    queueWrite(
      _doc.set({
        'active': active,
        if (active) 'resumedAt': DateTime.now().toIso8601String(),
      }, SetOptions(merge: true)),
    );
  }

  /// قرعة جديدة: يمسح المشاركين والسحبات السابقة (ولا يغيّر التشغيل).
  Future<void> reset() async {
    queueWrite(
      _doc.set({
        'startedAt': DateTime.now().toIso8601String(),
        'entries': <Map<String, dynamic>>[],
        'draws': <Map<String, dynamic>>[],
        'winner': null,
      }, SetOptions(merge: true)),
    );
  }

  /// يسجّل مشاركة. `arrayUnion` فتُضاف من أكثر من جهاز بلا تعارض.
  Future<void> addEntry({
    required String name,
    required String method,
    required double total,
    String phone = '',
  }) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    final entry = LotteryEntry(
      id: const Uuid().v4(),
      name: clean,
      method: method,
      total: total,
      at: DateTime.now(),
      phone: phone.trim(),
    );
    queueWrite(
      _doc.set({
        'entries': FieldValue.arrayUnion([entry.toMap()]),
      }, SetOptions(merge: true)),
    );
  }

  /// يسحب [count] فائزين ويحفظ السحبة.
  ///
  /// معاملة (transaction): الفائزون يُختارون ويُحفظون في خطوة واحدة، فلا
  /// يُخرج جهازان نتيجتين مختلفتين لنفس الضغطة. تحتاج اتصالاً بالإنترنت.
  /// [excludePrevious] يُبعد من فاز في سحبات سابقة من هذه القرعة.
  Future<LotteryDraw> drawWinners(
    int count, {
    bool excludePrevious = true,
    Random? random,
  }) {
    final id = const Uuid().v4();
    return _firestore.runTransaction((tx) async {
      final snap = await tx.get(_doc);
      final session = LotterySession.fromMap(snap.data());
      final now = DateTime.now();
      final winners = pickWinners(
        session.entries,
        count,
        random ?? Random.secure(),
        exclude: excludePrevious ? session.previousWinners : const [],
        now: now,
      );
      if (winners.isNotEmpty) {
        final record = LotteryDrawRecord(id: id, at: now, winners: winners);
        tx.set(_doc, {
          'draws': [for (final d in session.draws) d.toMap(), record.toMap()],
        }, SetOptions(merge: true));
      }
      return LotteryDraw(winners, session.entries, id: id);
    });
  }
}
