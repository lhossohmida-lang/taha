import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/providers/store_provider.dart';
import '../../../shared/services/queue_write.dart';
import '../domain/lottery_math.dart';

/// ما انتهى إليه السحب: الفائز (أو `null` بلا مشاركين) وكل المشاركات.
class LotteryDraw {
  final LotteryWinner? winner;
  final List<LotteryEntry> entries;
  const LotteryDraw(this.winner, this.entries);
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

  /// يفعّل قرعة جديدة: مشاركات فارغة، وتُمحى نتيجة القرعة السابقة.
  Future<void> start() async {
    queueWrite(
      _doc.set({
        'active': true,
        'startedAt': DateTime.now().toIso8601String(),
        'entries': <Map<String, dynamic>>[],
        'winner': null,
      }),
    );
  }

  /// يسجّل مشاركة. `arrayUnion` فتُضاف من أكثر من جهاز بلا تعارض.
  Future<void> addEntry({
    required String name,
    required String method,
    required double total,
  }) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    final entry = LotteryEntry(
      id: const Uuid().v4(),
      name: clean,
      method: method,
      total: total,
      at: DateTime.now(),
    );
    queueWrite(
      _doc.update({
        'entries': FieldValue.arrayUnion([entry.toMap()]),
      }),
    );
  }

  /// يغلق القرعة ويسحب الفائز مرة واحدة فقط.
  ///
  /// معاملة (transaction): لو ضغط جهازان «إغلاق» معاً فالثاني يرى القرعة
  /// مُغلقة ويعرض الفائز نفسه، لا فائزاً آخر. تحتاج اتصالاً بالإنترنت.
  Future<LotteryDraw> draw({Random? random}) {
    return _firestore.runTransaction((tx) async {
      final snap = await tx.get(_doc);
      final session = LotterySession.fromMap(snap.data());
      if (!session.active) return LotteryDraw(session.winner, session.entries);

      final winner = drawWinner(session.entries, random ?? Random.secure());
      tx.update(_doc, {
        'active': false,
        'closedAt': DateTime.now().toIso8601String(),
        'winner': winner?.toMap(),
      });
      return LotteryDraw(winner, session.entries);
    });
  }
}
