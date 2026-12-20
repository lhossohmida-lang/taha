import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../credit/domain/models/credit_account_model.dart';
import '../../credit/presentation/providers/credit_provider.dart';
import '../domain/sms_logic.dart';
import '../domain/sms_models.dart';
import 'sms_device_identity.dart';
import 'sms_events.dart';
import 'sms_repository.dart';
import 'sms_transport.dart';

final smsSenderProvider = Provider<SmsSender>((ref) {
  final sender = SmsSender(
    repo: () => ref.read(smsRepositoryProvider),
    transport: ref.read(smsTransportProvider),
    accounts: () async {
      final now = ref.read(creditAccountsProvider).value;
      if (now != null) return now;
      return ref
          .read(creditAccountsProvider.future)
          .timeout(const Duration(seconds: 20));
    },
    phoneFor: (account) => ref
        .read(smsEventsProvider)
        .phoneFor(phone: account.phoneNumber, name: account.customerName),
  );
  ref.onDispose(sender.stop);
  return sender;
});

/// يعمل على الهاتف المختار للإرسال فقط، ما دام التطبيق مفتوحاً فيه:
/// - يلتقط الرسائل المنتظرة ويرسلها واحدة واحدة من شريحته.
/// - يفحص الديون المتأخّرة كل نصف ساعة ويضع تذكيراتها في الطابور.
/// - يُعلم بقية الأجهزة أنه متّصل (آخر ظهور).
///
/// ضمانات عدم التكرار: الرسالة تُؤخذ في معاملة (لا يأخذها جهازان)، والتي
/// انقطع الهاتف أثناء إرسالها تبقى «قيد الإرسال» ولا تُعاد إلا يدوياً.
class SmsSender {
  final SmsRepository Function() repo;
  final SmsTransport transport;
  final Future<List<CreditAccount>> Function() accounts;
  final String? Function(CreditAccount account) phoneFor;

  /// التوقيت قابل للتغيير في الاختبارات.
  final Duration gap;
  final Duration scanEvery;
  final DateTime Function() clock;
  final Future<String> Function() deviceId;

  SmsSender({
    required this.repo,
    required this.transport,
    required this.accounts,
    required this.phoneFor,
    this.gap = const Duration(seconds: 3),
    this.scanEvery = const Duration(minutes: 30),
    DateTime Function()? clock,
    Future<String> Function()? deviceId,
  }) : clock = clock ?? DateTime.now,
       deviceId = deviceId ?? SmsDeviceIdentity.id;

  SmsSettings _settings = const SmsSettings();
  String? _me;
  StreamSubscription<List<SmsMessage>>? _sub;
  Timer? _tick;
  Timer? _scanTimer;
  Timer? _firstScan;
  List<SmsMessage> _pending = const [];
  bool _working = false;
  bool _scanning = false;

  bool get running => _sub != null;

  /// يُستدعى كلما تغيّرت الإعدادات: يبدأ إن كان هذا الهاتف هو المرسل،
  /// ويتوقّف إن لم يعد كذلك.
  Future<void> sync(SmsSettings settings) async {
    _settings = settings;
    if (!transport.supported) return stop();
    _me ??= await deviceId();
    if (settings.senderDeviceId != _me) return stop();
    if (running) return;
    await _start();
  }

  Future<void> _start() async {
    final r = repo();
    _sub = r.watchPending().listen((list) {
      _pending = list;
      unawaited(_drain());
    }, onError: (Object e) => debugPrint('sms pending stream: $e'));
    unawaited(r.heartbeat(_me!, clock()));
    _tick = Timer.periodic(const Duration(minutes: 1), (t) {
      if (t.tick % 5 == 0) unawaited(r.heartbeat(_me!, clock()));
      unawaited(_drain());
    });
    _scanTimer = Timer.periodic(scanEvery, (_) => unawaited(scanOverdue()));
    // أول فحص بعد دقيقة، حتى تُحمَّل حسابات الكريدي.
    _firstScan = Timer(const Duration(minutes: 1), () {
      if (running) unawaited(scanOverdue());
    });
  }

  void stop() {
    _sub?.cancel();
    _sub = null;
    _tick?.cancel();
    _tick = null;
    _scanTimer?.cancel();
    _scanTimer = null;
    _firstScan?.cancel();
    _firstScan = null;
    _pending = const [];
  }

  /// يرسل ما ينتظر، واحدة بعد الأخرى. لا يعمل مرتين في الوقت نفسه.
  Future<void> _drain() async {
    if (_working || !running) return;
    _working = true;
    try {
      while (running) {
        final now = clock();
        final next = _pending
            .where((m) => m.notBefore == null || !m.notBefore!.isAfter(now))
            .firstOrNull;
        if (next == null) break;
        _pending = _pending.where((m) => m.id != next.id).toList();
        final sent = await sendOne(next.id);
        if (sent && gap > Duration.zero) await Future<void>.delayed(gap);
      }
    } finally {
      _working = false;
    }
  }

  /// يأخذ رسالة ويرسلها. يرجع `true` إن خرجت فعلاً.
  @visibleForTesting
  Future<bool> sendOne(String id) async {
    final r = repo();
    final now = clock();
    SmsClaim claim;
    try {
      claim = await r.claim(id, deviceId: _me!, settings: _settings, now: now);
    } catch (e) {
      // بلا إنترنت: تبقى منتظرة وتُحاول لاحقاً.
      debugPrint('sms claim failed: $e');
      return false;
    }
    final msg = claim.message;
    if (msg == null) return false;
    try {
      await transport.send(msg.phone, msg.text, simId: _settings.senderSimId);
      await r.markSent(msg.id, clock());
      return true;
    } on SmsSendException catch (e) {
      await r.markFailed(msg.id, e.message);
    } catch (e) {
      await r.markFailed(msg.id, 'تعذّر الإرسال: $e');
    }
    return false;
  }

  /// يضع تذكيرات الديون المتأخّرة في الطابور (مرة لكل فترة لكل دين).
  ///
  /// لا يعمل خارج ساعات الإرسال، ولا يضع أكثر من [perRun] تذكيراً في المرة،
  /// حتى لا تخرج دفعة كبيرة حين يُشغَّل النظام أول مرة.
  Future<int> scanOverdue({int perRun = 20}) async {
    final s = _settings;
    final now = clock();
    if (_scanning || !s.isOn(SmsType.debtOverdue)) return 0;
    if (!withinSendingHours(now, s)) return 0;
    _scanning = true;
    var queued = 0;
    try {
      final r = repo();
      final list = await accounts();
      for (final a in list) {
        if (queued >= perRun) break;
        if (a.remainingAmount < 1) continue;
        final phone = phoneFor(a);
        if (phone == null) continue;
        final last =
            a.lastPaymentAt ??
            await r.lastCreditPayment(a.id).catchError((_) => null) ??
            a.createdAt;
        final period = overduePeriod(
          remaining: a.remainingAmount,
          lastActivity: last,
          now: now,
          settings: s,
        );
        if (period == null) continue;
        final group = overdueGroup(a.id, last);
        if (await r.countGroup(group) >= s.overdueMaxReminders) continue;
        final days = now.difference(last).inDays;
        final ok = await r.enqueueOnline(
          SmsMessage(
            id: overdueMessageId(a.id, last, period),
            group: group,
            type: SmsType.debtOverdue,
            phone: phone,
            text: buildSmsText(
              s,
              SmsType.debtOverdue,
              name: a.customerName,
              remaining: a.remainingAmount,
              days: days,
            ),
            customerName: a.customerName,
            createdAt: now,
          ),
        );
        if (ok) queued++;
      }
    } catch (e) {
      debugPrint('sms overdue scan: $e');
    } finally {
      _scanning = false;
    }
    return queued;
  }
}
