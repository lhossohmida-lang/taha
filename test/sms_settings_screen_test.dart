import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/sms/data/sms_repository.dart';
import 'package:taha_boutique/features/sms/data/sms_transport.dart';
import 'package:taha_boutique/features/sms/domain/sms_models.dart';
import 'package:taha_boutique/features/sms/presentation/sms_settings_screen.dart';

class FakeRepo implements SmsRepository {
  final saved = <SmsSettings>[];
  int cancelled = 0;
  @override
  String get storeId => 'shop';
  @override
  Future<void> saveSettings(SmsSettings s) async => saved.add(s);
  @override
  Future<int> cancelAllPending() async => cancelled++;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class PcTransport implements SmsTransport {
  @override
  bool get supported => false;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<FakeRepo> open(
  WidgetTester tester,
  SmsSettings s, {
  List<SmsDevice> devices = const [],
  List<SmsMessage> log = const [],
  Size size = const Size(1200, 2600),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = FakeRepo();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        smsRepositoryProvider.overrideWithValue(repo),
        smsSettingsProvider.overrideWith((ref) => Stream.value(s)),
        smsDevicesProvider.overrideWith((ref) => Stream.value(devices)),
        smsOutboxProvider.overrideWith((ref) => Stream.value(log)),
        smsTransportProvider.overrideWithValue(PcTransport()),
        smsThisDeviceIdProvider.overrideWith((ref) async => 'pc'),
      ],
      child: const MaterialApp(home: SmsSettingsScreen()),
    ),
  );
  await tester.pump();
  await tester.pump();
  return repo;
}

void main() {
  final phone = SmsDevice(
    id: 'ph',
    name: 'هاتف المحل',
    lastSeen: DateTime.now(),
    permissionGranted: true,
  );

  testWidgets('لا يُشغَّل النظام قبل اختيار هاتف يرسل', (tester) async {
    final repo = await open(tester, const SmsSettings());
    expect(find.textContaining('لا يوجد هاتف مسجّل بعد'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sms-master')));
    await tester.pump();
    expect(repo.saved, isEmpty);
    expect(find.textContaining('اختر أولاً الهاتف'), findsOneWidget);
  });

  testWidgets('اختيار الهاتف المرسل', (tester) async {
    final repo = await open(tester, const SmsSettings(), devices: [phone]);
    expect(find.text('هاتف المحل'), findsOneWidget);
    expect(find.textContaining('متّصل الآن'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sms-device-ph')));
    await tester.pump();
    expect(repo.saved.last.senderDeviceId, 'ph');
  });

  testWidgets('مع هاتف مختار: التشغيل يُحفظ', (tester) async {
    final repo = await open(
      tester,
      const SmsSettings(senderDeviceId: 'ph'),
      devices: [phone],
    );
    await tester.tap(find.byKey(const Key('sms-master')));
    await tester.pump();
    expect(repo.saved.last.enabled, isTrue);
  });

  testWidgets('الإطفاء يلغي ما ينتظر', (tester) async {
    final repo = await open(
      tester,
      const SmsSettings(enabled: true, senderDeviceId: 'ph'),
      devices: [phone],
    );
    expect(find.textContaining('يرسل من «هاتف المحل»'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sms-master')));
    await tester.pump();
    expect(repo.saved.last.enabled, isFalse);
    expect(repo.cancelled, 1);
  });

  testWidgets('نص الرسالة يُعدَّل ويُعايَن ويُحفظ', (tester) async {
    final repo = await open(tester, const SmsSettings(shopName: 'محل طه'));
    await tester.tap(find.text('دفعة من دين'));
    await tester.pumpAndSettle();
    final preview = find.byKey(const Key('sms-preview-debtPayment'));
    expect(tester.widget<Text>(preview).data, contains('أمينة'));

    await tester.enterText(
      find.byKey(const Key('sms-template-debtPayment')),
      'شكراً {الاسم}، الباقي {الباقي}',
    );
    await tester.pump();
    expect(tester.widget<Text>(preview).data, 'شكراً أمينة، الباقي 3500');
    await tester.tap(find.byKey(const Key('sms-save-debtPayment')));
    await tester.pump();
    expect(
      repo.saved.last.templates['debtPayment'],
      'شكراً {الاسم}، الباقي {الباقي}',
    );
  });

  testWidgets('إطفاء نوع واحد', (tester) async {
    final repo = await open(
      tester,
      const SmsSettings(enabled: true, senderDeviceId: 'ph'),
      devices: [phone],
    );
    await tester.tap(find.byKey(const Key('sms-type-switch-debtOverdue')));
    await tester.pump();
    expect(repo.saved.last.typeEnabled['debtOverdue'], isFalse);
  });

  testWidgets('السجلّ يعرض الحالة والسبب', (tester) async {
    await open(
      tester,
      const SmsSettings(),
      log: [
        SmsMessage(
          id: 'a',
          type: SmsType.deposit,
          phone: '0550123456',
          text: 'نص',
          customerName: 'هدى',
          status: SmsStatus.failed,
          error: 'لا رصيد',
          createdAt: DateTime(2026, 12, 20, 10),
        ),
      ],
    );
    expect(find.text('هدى • عربون (دفع جزء من السعر)'), findsOneWidget);
    await tester.tap(find.text('هدى • عربون (دفع جزء من السعر)'));
    await tester.pumpAndSettle();
    expect(find.text('لا رصيد'), findsOneWidget);
    expect(find.text('إعادة الإرسال'), findsOneWidget);
  });

  testWidgets('على هاتف ضيّق لا فيضان', (tester) async {
    final errors = <String>[];
    final original = FlutterError.onError;
    FlutterError.onError = (d) => errors.add(d.exceptionAsString());
    addTearDown(() => FlutterError.onError = original);
    await open(
      tester,
      const SmsSettings(enabled: true, senderDeviceId: 'ph'),
      devices: [phone],
      size: const Size(360, 3000),
    );
    FlutterError.onError = original;
    expect(errors, isEmpty);
  });
}
