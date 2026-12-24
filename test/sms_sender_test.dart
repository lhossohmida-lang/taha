import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/credit/domain/models/credit_account_model.dart';
import 'package:taha_boutique/features/customers/domain/models/customer_model.dart';
import 'package:taha_boutique/features/customers/presentation/providers/customer_provider.dart';
import 'package:taha_boutique/features/lottery/domain/lottery_math.dart';
import 'package:taha_boutique/features/sms/data/sms_events.dart';
import 'package:taha_boutique/features/sms/data/sms_repository.dart';
import 'package:taha_boutique/features/sms/data/sms_sender.dart';
import 'package:taha_boutique/features/sms/data/sms_transport.dart';
import 'package:taha_boutique/features/sms/domain/sms_models.dart';

/// طابور في الذاكرة يحاكي ما تفعله Firestore (المعرّف الواحد مرة واحدة).
class FakeRepo implements SmsRepository {
  final docs = <String, SmsMessage>{};
  final statuses = <String, String>{};
  final errors = <String, String>{};
  final groups = <String, int>{};
  int claims = 0;
  int heartbeats = 0;

  @override
  String get storeId => 'shop';

  @override
  Future<bool> enqueue(SmsMessage m) async {
    if (docs.containsKey(m.id)) return false;
    docs[m.id] = m;
    statuses[m.id] = m.status;
    if (m.group.isNotEmpty) groups[m.group] = (groups[m.group] ?? 0) + 1;
    return true;
  }

  @override
  Future<bool> enqueueOnline(SmsMessage m) => enqueue(m);

  @override
  Future<int> countGroup(String group) async => groups[group] ?? 0;

  @override
  Future<DateTime?> lastCreditPayment(String accountId) async => null;

  @override
  Stream<List<SmsMessage>> watchPending() => const Stream.empty();

  @override
  Future<void> heartbeat(String deviceId, DateTime now) async => heartbeats++;

  @override
  Future<SmsClaim> claim(
    String id, {
    required String deviceId,
    required SmsSettings settings,
    required DateTime now,
  }) async {
    claims++;
    if (statuses[id] != SmsStatus.pending) return const SmsClaim.none();
    statuses[id] = SmsStatus.sending;
    return SmsClaim.take(docs[id]);
  }

  @override
  Future<void> markSent(String id, DateTime at) async =>
      statuses[id] = SmsStatus.sent;

  @override
  Future<void> markFailed(String id, String error) async {
    statuses[id] = SmsStatus.failed;
    errors[id] = error;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// طابور يبثّ تغيّراته كما تفعل Firestore.
class LiveRepo extends FakeRepo {
  final _pending = StreamController<List<SmsMessage>>.broadcast();
  int failures = 0;

  void emit() => _pending.add([
        for (final m in docs.values)
          if (statuses[m.id] == SmsStatus.pending) m,
      ]);
  void emitStale(SmsMessage m) => _pending.add([m]);

  @override
  Stream<List<SmsMessage>> watchPending() => _pending.stream;

  @override
  Future<SmsClaim> claim(
    String id, {
    required String deviceId,
    required SmsSettings settings,
    required DateTime now,
  }) {
    if (failures-- > 0) throw StateError('offline');
    return super.claim(id, deviceId: deviceId, settings: settings, now: now);
  }
}

class FakeTransport implements SmsTransport {
  @override
  bool supported = true;
  final sent = <(String, String, int)>[];
  Object? fail;

  @override
  Future<bool> hasPermission() async => true;
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<Map<int, String>> sims() async => const {};

  @override
  Future<void> send(String phone, String text, {int simId = -1}) async {
    if (fail != null) throw fail!;
    sent.add((phone, text, simId));
  }
}

SmsMessage msg(String id) => SmsMessage(
  id: id,
  type: SmsType.test,
  phone: '0550123456',
  text: 'نص',
  createdAt: DateTime(2026, 12, 20, 10),
);

CreditAccount account(
  String id,
  String name, {
  String phone = '',
  double debt = 5000,
  double paid = 0,
  DateTime? last,
}) => CreditAccount(
  id: id,
  customerName: name,
  phoneNumber: phone,
  totalDebt: debt,
  paidAmount: paid,
  createdAt: DateTime(2026, 9, 1),
  lastPaymentAt: last,
);

void main() {
  final now = DateTime(2026, 12, 20, 11);
  const on = SmsSettings(enabled: true, senderDeviceId: 'me', senderSimId: 2);

  SmsSender sender(
    FakeRepo repo,
    FakeTransport t, {
    List<CreditAccount> accounts = const [],
  }) => SmsSender(
    repo: () => repo,
    transport: t,
    accounts: () async => accounts,
    phoneFor: (a) => a.phoneNumber.isEmpty ? null : a.phoneNumber,
    gap: Duration.zero,
    clock: () => now,
    deviceId: () async => 'me',
  );

  group('الهاتف المرسل', () {
    test('يعمل فقط على الهاتف المختار', () async {
      final repo = FakeRepo();
      final s = sender(repo, FakeTransport());
      await s.sync(on.copyWith(senderDeviceId: 'other'));
      expect(s.running, isFalse);
      await s.sync(on);
      expect(s.running, isTrue);
      await s.sync(on.copyWith(senderDeviceId: 'other'));
      expect(s.running, isFalse);
    });

    test('الحاسوب لا يرسل أبداً', () async {
      final s = sender(FakeRepo(), FakeTransport()..supported = false);
      await s.sync(on);
      expect(s.running, isFalse);
    });

    test('يرسل الرسالة من الشريحة المختارة ويسجّلها مُرسلة', () async {
      final repo = FakeRepo();
      final t = FakeTransport();
      final s = sender(repo, t);
      await s.sync(on);
      await repo.enqueue(msg('a'));

      expect(await s.sendOne('a'), isTrue);
      expect(t.sent.single, ('0550123456', 'نص', 2));
      expect(repo.statuses['a'], SmsStatus.sent);
      s.stop();
    });

    test('لا تُرسل الرسالة نفسها مرتين', () async {
      final repo = FakeRepo();
      final t = FakeTransport();
      final s = sender(repo, t);
      await s.sync(on);
      await repo.enqueue(msg('a'));
      await s.sendOne('a');
      expect(await s.sendOne('a'), isFalse);
      expect(t.sent, hasLength(1));
      s.stop();
    });

    test('فشل الإرسال يُسجَّل بسببه ولا يُعاد تلقائياً', () async {
      final repo = FakeRepo();
      final t = FakeTransport()..fail = const SmsSendException('لا رصيد');
      final s = sender(repo, t);
      await s.sync(on);
      await repo.enqueue(msg('a'));

      expect(await s.sendOne('a'), isFalse);
      expect(repo.statuses['a'], SmsStatus.failed);
      expect(repo.errors['a'], 'لا رصيد');
      t.fail = null;
      expect(await s.sendOne('a'), isFalse);
      expect(t.sent, isEmpty);
      s.stop();
    });
  });

  group('تذكير الديون المتأخّرة', () {
    final accounts = [
      account(
        'late',
        'أمينة',
        phone: '0550000001',
        last: DateTime(2026, 10, 1),
      ),
      account(
        'recent',
        'هدى',
        phone: '0550000002',
        last: DateTime(2026, 12, 10),
      ),
      account('nophone', 'ليلى', last: DateTime(2026, 9, 1)),
      account(
        'paid',
        'سارة',
        phone: '0550000003',
        paid: 5000,
        last: DateTime(2026, 9, 1),
      ),
      // لم يدفع أبداً: يُحسب من فتح الحساب.
      account('never', 'نور', phone: '0550000004'),
    ];

    test('يذكّر المتأخّر فقط، ومرة واحدة لكل فترة', () async {
      final repo = FakeRepo();
      final s = sender(repo, FakeTransport(), accounts: accounts);
      await s.sync(on);

      expect(await s.scanOverdue(), 2);
      final ids = repo.docs.keys.toList();
      expect(ids.where((i) => i.contains('_late_')), hasLength(1));
      expect(ids.where((i) => i.contains('_never_')), hasLength(1));
      expect(repo.docs.values.first.text, contains('أمينة'));

      // فحص ثانٍ في الفترة نفسها: لا شيء جديد.
      expect(await s.scanOverdue(), 0);
      s.stop();
    });

    test('لا يتجاوز أقصى عدد للتذكيرات', () async {
      final repo = FakeRepo();
      final s = sender(repo, FakeTransport(), accounts: [accounts.first]);
      await s.sync(on.copyWith(overdueMaxReminders: 1));
      expect(await s.scanOverdue(), 1);
      // فترة لاحقة: الحدّ بلغ.
      final later = SmsSender(
        repo: () => repo,
        transport: FakeTransport(),
        accounts: () async => [accounts.first],
        phoneFor: (a) => a.phoneNumber,
        clock: () => now.add(const Duration(days: 14)),
        deviceId: () async => 'me',
      );
      await later.sync(on.copyWith(overdueMaxReminders: 1));
      expect(await later.scanOverdue(), 0);
      s.stop();
      later.stop();
    });

    test('خارج ساعات الإرسال أو والنوع مطفأ: لا تذكير', () async {
      final repo = FakeRepo();
      final s = sender(repo, FakeTransport(), accounts: accounts);
      await s.sync(on.copyWith(sendFromHour: 14, sendToHour: 18));
      expect(await s.scanOverdue(), 0);
      await s.sync(on.copyWith(typeEnabled: {'debtOverdue': false}));
      expect(await s.scanOverdue(), 0);
      await s.sync(on.copyWith(enabled: false));
      expect(await s.scanOverdue(), 0);
      expect(repo.docs, isEmpty);
      s.stop();
    });

    test('لا يضع أكثر من الحدّ في المرة الواحدة', () async {
      final many = [
        for (var i = 0; i < 30; i++)
          account(
            'a$i',
            'زبونة $i',
            phone: '05500000${i.toString().padLeft(2, '0')}',
          ),
      ];
      final repo = FakeRepo();
      final s = sender(repo, FakeTransport(), accounts: many);
      await s.sync(on);
      expect(await s.scanOverdue(perRun: 20), 20);
      expect(await s.scanOverdue(perRun: 20), 10);
      s.stop();
    });
  });

  group('أحداث المحل ← رسائل', () {
    ProviderContainer container(
      FakeRepo repo,
      SmsSettings settings, {
      List<Customer> customers = const [],
    }) {
      final c = ProviderContainer(
        overrides: [
          smsRepositoryProvider.overrideWithValue(repo),
          smsSettingsProvider.overrideWith((ref) => Stream.value(settings)),
          customersProvider.overrideWith((ref) => Stream.value(customers)),
        ],
      );
      addTearDown(c.dispose);
      c.listen(customersProvider, (_, _) {});
      c.listen(smsSettingsProvider, (_, _) {});
      return c;
    }

    test('النظام مطفأ: لا تُكتب أي رسالة', () async {
      final repo = FakeRepo();
      final c = container(repo, const SmsSettings());
      await Future<void>.delayed(Duration.zero);
      final ok = await c
          .read(smsEventsProvider)
          .debtPayment(
            paymentId: 'p1',
            name: 'هدى',
            phone: '0550123456',
            amount: 1000,
            remainingAfter: 2000,
          );
      expect(ok, isFalse);
      expect(repo.docs, isEmpty);
    });

    test('دفعة ثم تسديد كامل، والحدث الواحد رسالة واحدة', () async {
      final repo = FakeRepo();
      final c = container(repo, on);
      await Future<void>.delayed(Duration.zero);
      final ev = c.read(smsEventsProvider);
      expect(
        await ev.debtPayment(
          paymentId: 'p1',
          name: 'هدى',
          phone: '0550123456',
          amount: 1000,
          remainingAfter: 2000,
        ),
        isTrue,
      );
      expect(
        await ev.debtPayment(
          paymentId: 'p1',
          name: 'هدى',
          phone: '0550123456',
          amount: 1000,
          remainingAfter: 2000,
        ),
        isFalse,
      );
      expect(
        await ev.debtPayment(
          paymentId: 'p2',
          name: 'هدى',
          phone: '0550123456',
          amount: 2000,
          remainingAfter: 0,
        ),
        isTrue,
      );
      expect(repo.docs.keys, ['debtPayment_p1', 'debtCleared_p2']);
      expect(repo.docs['debtPayment_p1']!.text, contains('2000'));
    });

    test(
      'الرقم يُؤخذ من خانة الزبائن إن لم يُكتب، وبلا رقم لا رسالة',
      () async {
        final repo = FakeRepo();
        final c = container(
          repo,
          on,
          customers: [
            Customer(
              id: 'c1',
              name: 'أمينة',
              phoneNumber: '0661 22 33 44',
              createdAt: DateTime(2026),
            ),
          ],
        );
        await Future<void>.delayed(Duration.zero);
        final ev = c.read(smsEventsProvider);
        expect(
          await ev.deposit(
            reservationId: 'r1',
            name: 'أمينة',
            deposit: 1000,
            total: 4000,
          ),
          isTrue,
        );
        expect(repo.docs['deposit_r1']!.phone, '0661223344');
        expect(
          await ev.deposit(
            reservationId: 'r2',
            name: 'مجهولة',
            deposit: 1000,
            total: 4000,
          ),
          isFalse,
        );
      },
    );

    test('فائزو القرعة: رسالة لكل من له رقم', () async {
      final repo = FakeRepo();
      final c = container(repo, on);
      await Future<void>.delayed(Duration.zero);
      final winners = [
        LotteryWinner(
          name: 'سارة',
          phone: '0550000001',
          tickets: 1,
          totalTickets: 3,
          participants: 3,
          at: now,
        ),
        LotteryWinner(
          name: 'ليلى',
          tickets: 1,
          totalTickets: 3,
          participants: 3,
          at: now,
        ),
      ];
      expect(await c.read(smsEventsProvider).lotteryWinners('d1', winners), 1);
      expect(repo.docs.values.single.text, contains('سارة'));
    });

    test('النوع الذي أطفأه البائع لا يُرسل', () async {
      final repo = FakeRepo();
      final c = container(repo, on.copyWith(typeEnabled: {'creditSale': false}));
      await Future<void>.delayed(Duration.zero);
      expect(
        await c
            .read(smsEventsProvider)
            .creditSale(
              saleId: 's1',
              name: 'هدى',
              phone: '0550123456',
              amount: 3000,
              remainingAfter: 3000,
            ),
        isFalse,
      );
    });

    test('دفعة فارسمون: رسالة بالمبلغ والباقي', () async {
      final repo = FakeRepo();
      final c = container(repo, on);
      await Future<void>.delayed(Duration.zero);
      await c.read(smsEventsProvider).reservationPayment(
            paymentId: 'p9',
            name: 'هدى',
            phone: '0550123456',
            amount: 700,
            total: 2500,
            remainingAfter: 800,
          );
      final text = repo.docs['reservationPayment_p9']!.text;
      expect(text, contains('700'));
      expect(text, contains('800'));
    });
  });

  group('دون انتظار', () {
    SmsSender live(LiveRepo repo, FakeTransport t, {List<bool>? alive}) =>
        SmsSender(
          repo: () => repo,
          transport: t,
          accounts: () async => const [],
          phoneFor: (_) => null,
          gap: Duration.zero,
          retryAfter: const Duration(milliseconds: 40),
          deviceId: () async => 'me',
          keepAlive: (v) async => alive?.add(v),
        );

    test('تُرسل لحظة وصولها إلى الطابور', () async {
      final repo = LiveRepo();
      final t = FakeTransport();
      final s = live(repo, t);
      await s.sync(on);
      await repo.enqueue(msg('a'));
      repo.emit();
      await pumpEventQueue();
      expect(t.sent, hasLength(1));
      s.stop();
    });

    test('انقطاع عابر: تُعاد المحاولة وحدها ولا تنتظر رسالة أخرى', () async {
      final repo = LiveRepo()..failures = 2;
      final t = FakeTransport();
      final s = live(repo, t);
      await s.sync(on);
      await repo.enqueue(msg('a'));
      repo.emit();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(t.sent, isEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(t.sent, hasLength(1));
      // تحديث متأخّر ما زال يعرضها: لا تُرسل ثانية.
      repo.emitStale(msg('a'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(t.sent, hasLength(1));
      s.stop();
    });

    test('يبقى حيّاً في الخلفية ما دام يرسل فقط', () async {
      final alive = <bool>[];
      final s = live(LiveRepo(), FakeTransport(), alive: alive);
      await s.sync(on);
      await s.sync(on);
      expect(alive, [true]);
      await s.sync(on.copyWith(enabled: false));
      expect(alive, [true, false]);
      await s.sync(on);
      await s.sync(on.copyWith(senderDeviceId: 'other'));
      expect(alive, [true, false, true, false]);
    });
  });
}
