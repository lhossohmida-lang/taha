import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/store_provider.dart';
import '../../../shared/services/queue_write.dart';
import '../domain/sms_logic.dart';
import '../domain/sms_models.dart';

final smsRepositoryProvider = Provider<SmsRepository>((ref) {
  final storeId = ref.watch(storeIdProvider);
  return SmsRepository(FirebaseFirestore.instance, storeId: storeId ?? '');
});

final smsSettingsProvider = StreamProvider<SmsSettings>((ref) {
  return ref.watch(smsRepositoryProvider).watchSettings();
});

final smsDevicesProvider = StreamProvider<List<SmsDevice>>((ref) {
  return ref.watch(smsRepositoryProvider).watchDevices();
});

final smsOutboxProvider = StreamProvider<List<SmsMessage>>((ref) {
  return ref.watch(smsRepositoryProvider).watchRecent();
});

/// سبب لعدم أخذ رسالة من الطابور.
class SmsClaim {
  final SmsMessage? message;
  final String? skippedReason;
  const SmsClaim.take(this.message) : skippedReason = null;
  const SmsClaim.skip(this.skippedReason) : message = null;
  const SmsClaim.none() : message = null, skippedReason = null;
}

/// كل ما يخصّ الرسائل في Firestore:
/// - `settings/sms` الإعدادات.
/// - `sms_outbox/{id}` طابور الرسائل وسجلّها معاً.
/// - `sms_devices/{id}` الهواتف التي يمكنها الإرسال.
/// - `sms_stats/{يوم}` عدّاد اليوم (للحدود اليومية).
class SmsRepository {
  final FirebaseFirestore _firestore;
  final String storeId;

  SmsRepository(this._firestore, {required this.storeId});

  DocumentReference<Map<String, dynamic>> get _store =>
      _firestore.collection('stores').doc(storeId);
  DocumentReference<Map<String, dynamic>> get _settings =>
      _store.collection('settings').doc('sms');
  CollectionReference<Map<String, dynamic>> get _outbox =>
      _store.collection('sms_outbox');
  CollectionReference<Map<String, dynamic>> get _devices =>
      _store.collection('sms_devices');
  DocumentReference<Map<String, dynamic>> _stats(DateTime t) =>
      _store.collection('sms_stats').doc(dayKey(t));

  bool get _ready => storeId.isNotEmpty;

  // ── الإعدادات ──────────────────────────────────────────────

  Stream<SmsSettings> watchSettings() {
    if (!_ready) return Stream.value(const SmsSettings());
    return _settings.snapshots().map((d) => SmsSettings.fromMap(d.data()));
  }

  Future<void> saveSettings(SmsSettings settings) async {
    if (!_ready) return;
    queueWrite(_settings.set(settings.toMap()));
  }

  // ── الهواتف ────────────────────────────────────────────────

  Stream<List<SmsDevice>> watchDevices() {
    if (!_ready) return Stream.value(const []);
    return _devices.snapshots().map(
      (s) => s.docs.map((d) => SmsDevice.fromMap(d.id, d.data())).toList(),
    );
  }

  Future<void> saveDevice(SmsDevice device) async {
    if (!_ready) return;
    queueWrite(
      _devices.doc(device.id).set(device.toMap(), SetOptions(merge: true)),
    );
  }

  Future<void> heartbeat(String deviceId, DateTime now) async {
    if (!_ready) return;
    queueWrite(
      _devices.doc(deviceId).set({
        'lastSeen': now.toIso8601String(),
      }, SetOptions(merge: true)),
    );
  }

  Future<void> removeDevice(String deviceId) async {
    if (!_ready) return;
    queueWrite(_devices.doc(deviceId).delete());
  }

  // ── الطابور ────────────────────────────────────────────────

  /// يضع رسالة في الطابور مرة واحدة فقط.
  ///
  /// المعرّف مبني من الحدث؛ إن وُجدت رسالة بالمعرّف نفسه (أُرسلت أو لا) لا
  /// يُكتب شيء ويرجع `false`. بلا إنترنت تُكتب مباشرة وتُرسل حين يعود الاتصال
  /// (الحدث نفسه لا يتكرّر، فلا خطر تكرار).
  Future<bool> enqueue(SmsMessage message) async {
    if (!_ready) return false;
    final doc = _outbox.doc(message.id);
    try {
      return await _firestore
          .runTransaction((tx) async {
            final snap = await tx.get(doc);
            if (snap.exists) return false;
            tx.set(doc, message.toMap());
            return true;
          })
          .timeout(const Duration(seconds: 8));
    } catch (e) {
      debugPrint('sms enqueue offline ($e) — queued locally');
      queueWrite(doc.set(message.toMap()));
      return true;
    }
  }

  /// يضع الرسالة في الطابور فقط إن لم توجد (يحتاج إنترنت). للتذكيرات التي
  /// يفحصها الهاتف دورياً: بلا اتصال لا يُكتب شيء ويُعاد الفحص لاحقاً.
  Future<bool> enqueueOnline(SmsMessage message) async {
    if (!_ready) return false;
    final doc = _outbox.doc(message.id);
    return _firestore.runTransaction((tx) async {
      final snap = await tx.get(doc);
      if (snap.exists) return false;
      tx.set(doc, message.toMap());
      return true;
    });
  }

  Stream<List<SmsMessage>> watchRecent({int limit = 100}) {
    if (!_ready) return Stream.value(const []);
    return _outbox
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (s) => s.docs.map((d) => SmsMessage.fromMap(d.id, d.data())).toList(),
        );
  }

  /// الرسائل المنتظرة (للهاتف المرسل)، الأقدم أولاً.
  Stream<List<SmsMessage>> watchPending() {
    if (!_ready) return Stream.value(const []);
    return _outbox
        .where('status', isEqualTo: SmsStatus.pending)
        .limit(50)
        .snapshots()
        .map((s) {
          final list = s.docs
              .map((d) => SmsMessage.fromMap(d.id, d.data()))
              .toList();
          list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
          return list;
        });
  }

  /// يأخذ الهاتف رسالة ليرسلها، في معاملة واحدة مع عدّاد اليوم.
  ///
  /// - رسالة لم تعد «في الانتظار» (أخذها غيره أو أُلغيت) ← لا شيء.
  /// - رسالة انتظرت أكثر من يوم ← «لم تُرسل» (قديمة؛ لا نفاجئ الزبون بها).
  /// - تجاوز حدّ اليوم أو حدّ الرقم ← «لم تُرسل» مع السبب.
  Future<SmsClaim> claim(
    String messageId, {
    required String deviceId,
    required SmsSettings settings,
    required DateTime now,
  }) {
    final doc = _outbox.doc(messageId);
    final stats = _stats(now);
    return _firestore.runTransaction((tx) async {
      final snap = await tx.get(doc);
      if (!snap.exists) return const SmsClaim.none();
      final msg = SmsMessage.fromMap(snap.id, snap.data()!);
      if (msg.status != SmsStatus.pending) return const SmsClaim.none();
      if (msg.notBefore != null && msg.notBefore!.isAfter(now)) {
        return const SmsClaim.none();
      }

      String? skip;
      if (now.difference(msg.createdAt) > const Duration(hours: 24)) {
        skip = 'انتظرت أكثر من يوم دون أن يكون الهاتف المرسل متّصلاً';
      }
      final statSnap = await tx.get(stats);
      final data = statSnap.data() ?? const {};
      final total = (data['total'] as num?)?.toInt() ?? 0;
      final phones = data['phones'] is Map ? data['phones'] as Map : const {};
      final forPhone = (phones[msg.phone] as num?)?.toInt() ?? 0;
      if (skip == null && total >= settings.dailyLimit) {
        skip = 'بلغ عدد رسائل اليوم الحدّ (${settings.dailyLimit})';
      }
      if (skip == null && forPhone >= settings.perPhoneDailyLimit) {
        skip = 'هذا الرقم استلم ${settings.perPhoneDailyLimit} رسائل اليوم';
      }

      if (skip != null) {
        tx.update(doc, {'status': SmsStatus.skipped, 'error': skip});
        return SmsClaim.skip(skip);
      }

      tx.update(doc, {
        'status': SmsStatus.sending,
        'claimedBy': deviceId,
        'claimedAt': now.toIso8601String(),
      });
      tx.set(stats, {
        'total': FieldValue.increment(1),
        'phones': {msg.phone: FieldValue.increment(1)},
      }, SetOptions(merge: true));
      return SmsClaim.take(msg);
    });
  }

  Future<void> markSent(String id, DateTime at) async {
    queueWrite(
      _outbox.doc(id).update({
        'status': SmsStatus.sent,
        'sentAt': at.toIso8601String(),
        'error': '',
      }),
    );
  }

  Future<void> markFailed(String id, String error) async {
    queueWrite(
      _outbox.doc(id).update({'status': SmsStatus.failed, 'error': error}),
    );
  }

  /// إعادة إرسال يدوية (من السجلّ). لا تحدث تلقائياً أبداً.
  Future<void> retry(String id, DateTime now) async {
    queueWrite(
      _outbox.doc(id).update({
        'status': SmsStatus.pending,
        'createdAt': now.toIso8601String(),
        'error': '',
        'claimedBy': '',
        'notBefore': null,
      }),
    );
  }

  Future<void> cancel(String id) async {
    queueWrite(_outbox.doc(id).update({'status': SmsStatus.cancelled}));
  }

  /// يلغي كل ما ينتظر (حين يُطفأ النظام).
  Future<int> cancelAllPending() async {
    if (!_ready) return 0;
    final snap = await _outbox
        .where('status', isEqualTo: SmsStatus.pending)
        .get();
    for (final d in snap.docs) {
      queueWrite(d.reference.update({'status': SmsStatus.cancelled}));
    }
    return snap.docs.length;
  }

  // ── الديون (للتذكيرات) ─────────────────────────────────────

  /// عدد الرسائل التي تحمل العلامة نفسها (ما عدا الملغاة والتي لم تُرسل).
  Future<int> countGroup(String group) async {
    final snap = await _outbox.where('group', isEqualTo: group).get();
    return snap.docs
        .map((d) => '${d.data()['status'] ?? ''}')
        .where((s) => s != SmsStatus.cancelled && s != SmsStatus.skipped)
        .length;
  }

  /// تاريخ آخر دفعة لحساب كريدي (للحسابات القديمة التي لا تحفظه).
  Future<DateTime?> lastCreditPayment(String accountId) async {
    final snap = await _store
        .collection('credit_payments')
        .where('accountId', isEqualTo: accountId)
        .orderBy('timestamp', descending: true)
        .limit(1)
        .get();
    if (snap.docs.isEmpty) return null;
    return DateTime.tryParse('${snap.docs.first.data()['timestamp'] ?? ''}');
  }
}
