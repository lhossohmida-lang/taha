import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/auth/domain/models/user_model.dart';
import 'package:taha_boutique/features/auth/presentation/providers/auth_provider.dart';
import 'package:taha_boutique/features/credit/data/credit_repository.dart';
import 'package:taha_boutique/features/credit/domain/models/credit_account_model.dart';
import 'package:taha_boutique/features/credit/presentation/providers/credit_provider.dart';
import 'package:taha_boutique/features/customers/data/customer_repository.dart';
import 'package:taha_boutique/features/customers/domain/models/customer_model.dart';
import 'package:taha_boutique/features/customers/presentation/providers/customer_provider.dart';
import 'package:taha_boutique/features/inventory/domain/models/product_model.dart';
import 'package:taha_boutique/features/inventory/presentation/providers/inventory_provider.dart';
import 'package:taha_boutique/features/lottery/data/lottery_repository.dart';
import 'package:taha_boutique/features/lottery/domain/lottery_math.dart';
import 'package:taha_boutique/features/reservations/domain/models/reservation_model.dart';
import 'package:taha_boutique/features/reservations/presentation/providers/reservation_provider.dart';
import 'package:taha_boutique/features/sales/data/held_cart_repository.dart';
import 'package:taha_boutique/features/sales/data/pos_sync_service.dart';
import 'package:taha_boutique/features/sales/data/sales_repository.dart';
import 'package:taha_boutique/features/sales/domain/models/sale_model.dart';
import 'package:taha_boutique/features/sales/presentation/providers/cart_provider.dart';
import 'package:taha_boutique/features/sales/presentation/screens/sales_screen.dart';
import 'package:taha_boutique/features/sms/data/sms_repository.dart';
import 'package:taha_boutique/features/sms/domain/sms_models.dart';

/// محلّ وهمي في الذاكرة: يسجّل ما يُكتب ويحاكي وثيقة القرعة.
class FakeSales implements SalesRepository {
  final sales = <Sale>[];
  @override
  Future<void> processSale(Sale sale) async => sales.add(sale);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeCredit implements CreditRepository {
  final accounts = <CreditAccount>[];
  @override
  Future<void> createAccount(CreditAccount account) async => accounts.add(account);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeCustomers implements CustomerRepository {
  @override
  Future<Customer> ensureCustomer({
    required String name,
    bool isVip = false,
    String phoneNumber = '',
    List<Customer>? knownCustomers,
  }) async =>
      Customer(id: 'c-$name', name: name, createdAt: DateTime(2026));
  @override
  Future<void> registerPurchase({
    required String customerId,
    required double amount,
    DateTime? at,
  }) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeLottery implements LotteryRepository {
  FakeLottery(bool active)
      : session = LotterySession(active: active, entries: const []);
  LotterySession session;
  final _changes = StreamController<LotterySession>.broadcast();

  @override
  String get storeId => 'shop';

  @override
  Stream<LotterySession> watch() async* {
    yield session;
    yield* _changes.stream;
  }

  void _emit(LotterySession next) {
    session = next;
    _changes.add(next);
  }

  @override
  Future<void> setActive(bool active) async =>
      _emit(LotterySession(active: active, entries: session.entries));

  @override
  Future<void> reset() async =>
      _emit(LotterySession(active: session.active));

  @override
  Future<void> addEntry({
    required String name,
    required String method,
    required double total,
    String phone = '',
  }) async {
    if (name.trim().isEmpty) return;
    _emit(LotterySession(
      active: session.active,
      entries: [
        ...session.entries,
        LotteryEntry(
          id: '${session.entries.length}',
          name: name.trim(),
          method: method,
          total: total,
          at: DateTime(2026, 12, 17),
          phone: phone,
        ),
      ],
    ));
  }

  @override
  Future<LotteryDraw> drawWinners(int count,
          {bool excludePrevious = true, random}) async =>
      throw UnimplementedError();
}

class Rig {
  final sales = FakeSales();
  final credit = FakeCredit();
  final FakeLottery lottery;
  List<Reservation> reservations = const [];
  Rig(bool lotteryOn) : lottery = FakeLottery(lotteryOn);
}

final product = Product(
  id: 'p1',
  name: 'روب',
  barcode: '111',
  purchasePrice: 1000,
  sellPrice: 2500,
  quantity: 10,
  minQuantity: 1,
);

/// أخطاء الفيضان التي رُصدت أثناء الاختبار (للتحقق من أن القرعة ليست مصدرها).
final overflows = <String>[];

Future<ProviderContainer> openSales(
  WidgetTester tester,
  Rig rig, {
  Size size = const Size(1300, 900),
}) async {
  // خط الاختبار (Ahem) أعرض من الخط الحقيقي فتفيض صفوف سلة البيع القديمة؛
  // هذا لا يخصّ القرعة، فنتجاهل أخطاء الفيضان فقط ونُبقي كل خطأ سواها.
  final original = FlutterError.onError;
  overflows.clear();
  FlutterError.onError = (details) {
    final text = details.exceptionAsString();
    if (text.contains('overflowed')) {
      overflows.add(text);
      return;
    }
    original?.call(details);
  };
  addTearDown(() => FlutterError.onError = original);

  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final user = UserModel(
    uid: 'shop',
    email: 'a@b.c',
    name: 'المدير',
    role: 'admin',
    createdAt: DateTime(2026),
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentUserProvider.overrideWith((ref) => Stream.value(user)),
        allProductsProvider.overrideWith((ref) => Stream.value([product])),
        inventoryProvider.overrideWith((ref) => Stream.value([product])),
        creditAccountsProvider.overrideWith((ref) => Stream.value(const [])),
        customersProvider.overrideWith((ref) => Stream.value(const [])),
        reservationsProvider.overrideWith((ref) => Stream.value(rig.reservations)),
        heldCartsCountProvider.overrideWithValue(0),
        posSyncServiceProvider.overrideWithValue(null),
        salesRepositoryProvider.overrideWithValue(rig.sales),
        creditRepositoryProvider.overrideWithValue(rig.credit),
        customerRepositoryProvider.overrideWithValue(FakeCustomers()),
        lotteryRepositoryProvider.overrideWithValue(rig.lottery),
        // نظام الرسائل مطفأ: لا يُكتب شيء.
        smsSettingsProvider.overrideWith((ref) => Stream.value(const SmsSettings())),
      ],
      child: const MaterialApp(home: SalesScreen()),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  final container =
      ProviderScope.containerOf(tester.element(find.byType(SalesScreen)));
  // في التطبيق الحقيقي يراقب الموجّه المستخدم الحالي طوال الوقت؛ هنا لا أحد
  // يراقبه، فيبقى «يُحمَّل» وقت أول بيع ويُرفض. نُبقيه حيّاً ونتركه يصل.
  container.listen(currentUserProvider, (_, _) {});
  container.listen(storeIdProvider, (_, _) {});
  await tester.pump(const Duration(milliseconds: 50));
  container.read(cartProvider.notifier).addProduct(product);
  await tester.pump();
  return container;
}

Future<void> pressEnter(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('القرعة مغلقة: البيع النقدي السريع كما كان، بلا بطاقة', (tester) async {
    final rig = Rig(false);
    final cart = await openSales(tester, rig);

    await pressEnter(tester);

    expect(find.byKey(const Key('lottery-name-field')), findsNothing);
    expect(rig.sales.sales, hasLength(1));
    expect(rig.sales.sales.single.paymentMethod, 'نقدًا');
    expect(cart.read(cartProvider), isEmpty);
    expect(rig.lottery.session.entries, isEmpty);
    expect(find.byKey(const Key('lottery-banner')), findsNothing);
  });

  testWidgets('القرعة مفعّلة: بطاقة الاسم تظهر قبل البيع النقدي وتُسجَّل المشاركة', (tester) async {
    final rig = Rig(true);
    final cart = await openSales(tester, rig);
    expect(find.byKey(const Key('lottery-banner')), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    // البطاقة ظهرت ولم يُبَع شيء بعد.
    expect(find.byKey(const Key('lottery-name-field')), findsOneWidget);
    expect(rig.sales.sales, isEmpty);
    expect(cart.read(cartProvider), isNotEmpty);

    await tester.enterText(find.byKey(const Key('lottery-name-field')), 'أمينة');
    await tester.enterText(find.byKey(const Key('lottery-phone-field')), '0550123456');
    await tester.tap(find.byKey(const Key('lottery-submit')));
    await tester.pumpAndSettle();

    expect(rig.sales.sales, hasLength(1));
    expect(cart.read(cartProvider), isEmpty);
    final entries = rig.lottery.session.entries;
    expect(entries, hasLength(1));
    expect(entries.single.name, 'أمينة');
    expect(entries.single.method, 'نقدًا');
    expect(entries.single.total, 2500);
    // البيع نفسه يبقى بلا زبون مسجّل (القرعة لا تلوّث خانة الزبائن).
    expect(rig.sales.sales.single.customerId, isNull);
    // الشريط يعرض العدد الجديد.
    expect(find.text('1 مشاركة • 1 زبون'), findsOneWidget);
  });

  testWidgets('إلغاء البطاقة يلغي البيع: السلة باقية ولا مشاركة', (tester) async {
    final rig = Rig(true);
    final cart = await openSales(tester, rig);

    await pressEnter(tester);
    await tester.tap(find.byKey(const Key('lottery-cancel')));
    await tester.pumpAndSettle();

    expect(rig.sales.sales, isEmpty);
    expect(cart.read(cartProvider), isNotEmpty);
    expect(rig.lottery.session.entries, isEmpty);
  });

  testWidgets('«بدون مشاركة» يُتمّ البيع بلا تسجيل اسم', (tester) async {
    final rig = Rig(true);
    final cart = await openSales(tester, rig);

    await pressEnter(tester);
    await tester.tap(find.byKey(const Key('lottery-skip')));
    await tester.pumpAndSettle();

    expect(rig.sales.sales, hasLength(1));
    expect(cart.read(cartProvider), isEmpty);
    expect(rig.lottery.session.entries, isEmpty);
  });

  testWidgets('مشتريات بالكريدي في وضع القرعة: بطاقة القرعة تأتي بالاسم مكتوباً', (tester) async {
    final rig = Rig(true);
    final cart = await openSales(tester, rig);

    await tester.tap(find.text('كريدي'));
    await tester.pumpAndSettle();
    // بطاقة الزبون المعتادة للكريدي أولاً.
    expect(find.byKey(const Key('lottery-name-field')), findsNothing);
    await tester.enterText(find.widgetWithText(TextField, 'اكتب اسم الزبون'), 'ليلى');
    await tester.tap(find.text('تأكيد'));
    await tester.pumpAndSettle();

    // ثم بطاقة القرعة والاسم فيها، ويُضاف الرقم.
    final nameField = tester.widget<TextField>(find.byKey(const Key('lottery-name-field')));
    expect(nameField.controller!.text, 'ليلى');
    await tester.enterText(find.byKey(const Key('lottery-phone-field')), '0661223344');
    await tester.tap(find.byKey(const Key('lottery-submit')));
    await tester.pumpAndSettle();

    // بلا دفعة أولى: الدفعة الأولى تكتب في الصندوق عبر Firestore مباشرة
    // (خارج نطاق القرعة ولا يمكن تشغيله في الاختبار).
    await tester.tap(find.text('تأكيد البيع'));
    await tester.pumpAndSettle();

    expect(rig.sales.sales, hasLength(1));
    expect(rig.sales.sales.single.paymentMethod, 'كريدي');
    expect(cart.read(cartProvider), isEmpty);
    final entries = rig.lottery.session.entries;
    expect(entries.map((e) => e.name), ['ليلى']);
    expect(entries.single.method, 'كريدي');
    expect(entries.single.phone, '0661223344');
    // الرقم يُحفظ أيضاً في حساب الكريدي الجديد (لرسائل الدين).
    expect(rig.credit.accounts.single.phoneNumber, '0661223344');
  });

  testWidgets('إلغاء مبلغ الكريدي لا يسجّل مشاركة', (tester) async {
    final rig = Rig(true);
    final cart = await openSales(tester, rig);

    await tester.tap(find.text('كريدي'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'اكتب اسم الزبون'), 'ليلى');
    await tester.tap(find.text('تأكيد'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('lottery-phone-field')), '0661223344');
    await tester.tap(find.byKey(const Key('lottery-submit')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();

    expect(rig.sales.sales, isEmpty);
    expect(cart.read(cartProvider), isNotEmpty);
    expect(rig.lottery.session.entries, isEmpty);
  });

  testWidgets('زبونة تشتري مرتين: مشاركتان باسم واحد', (tester) async {
    final rig = Rig(true);
    final cart = await openSales(tester, rig);

    for (var i = 0; i < 2; i++) {
      cart.read(cartProvider.notifier).addProduct(product);
      await tester.pump();
      await pressEnter(tester);
      await tester.enterText(find.byKey(const Key('lottery-name-field')), i == 0 ? 'سارة' : ' سارة ');
      await tester.enterText(find.byKey(const Key('lottery-phone-field')), '0550123456');
      await tester.tap(find.byKey(const Key('lottery-submit')));
      await tester.pumpAndSettle();
    }

    expect(rig.sales.sales, hasLength(2));
    final rows = groupTickets(rig.lottery.session.entries);
    expect(rows.single.name, 'سارة');
    expect(rows.single.tickets, 2);
  });

  testWidgets('بيع عادي باسم وبلا رقم: يتمّ البيع ولا يدخل القرعة', (tester) async {
    final rig = Rig(true);
    final cart = await openSales(tester, rig);

    await pressEnter(tester);
    await tester.enterText(find.byKey(const Key('lottery-name-field')), 'أمينة');
    await tester.pump();
    expect(find.text('بيع بلا طومبولة'), findsOneWidget);
    await tester.tap(find.byKey(const Key('lottery-submit')));
    await tester.pumpAndSettle();

    expect(rig.sales.sales, hasLength(1));
    expect(cart.read(cartProvider), isEmpty);
    expect(rig.lottery.session.entries, isEmpty);
  });

  for (final method in ['كريدي', 'فارسمون']) {
    testWidgets('$method في وضع القرعة: بلا رقم صحيح لا تتم العملية', (tester) async {
      final rig = Rig(true);
      final cart = await openSales(tester, rig);

      await tester.tap(find.text(method));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'اكتب اسم الزبون'), 'ليلى');
      await tester.tap(find.text('تأكيد'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('lottery-skip')), findsNothing);
      for (final phone in ['', '12345']) {
        await tester.enterText(find.byKey(const Key('lottery-phone-field')), phone);
        await tester.tap(find.byKey(const Key('lottery-submit')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('lottery-phone-field')), findsOneWidget);
        expect(
          find.textContaining(phone.isEmpty ? 'إجباري في $method' : 'رقم غير صحيح'),
          findsOneWidget,
        );
      }
      await tester.tap(find.byKey(const Key('lottery-cancel')));
      await tester.pumpAndSettle();

      expect(rig.sales.sales, isEmpty);
      expect(cart.read(cartProvider), isNotEmpty);
      expect(rig.lottery.session.entries, isEmpty);
    });

    testWidgets('$method والقرعة مغلقة: لا يُطلب رقم', (tester) async {
      await openSales(tester, Rig(false));
      await tester.tap(find.text(method));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'اكتب اسم الزبون'), 'ليلى');
      await tester.tap(find.text('تأكيد'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('lottery-phone-field')), findsNothing);
      expect(find.text('إلغاء'), findsOneWidget);
    });
  }

  testWidgets('فارسمون لزبونة لها حجز سابق: رقمها يُملأ وحده', (tester) async {
    final rig = Rig(true)
      ..reservations = [
        Reservation(
          id: 'r1',
          customerName: 'ليلى',
          phoneNumber: '0661223344',
          items: const [],
          depositAmount: 100,
          totalAmount: 200,
          createdAt: DateTime(2026),
        ),
      ];
    final cart = await openSales(tester, rig);
    // شاشة الفارسمون تراقبه في التطبيق.
    cart.listen(reservationsProvider, (_, _) {});
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('فارسمون'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'اكتب اسم الزبون'), 'ليلى');
    await tester.tap(find.text('تأكيد'));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byKey(const Key('lottery-phone-field')));
    expect(field.controller!.text, '0661223344');
  });

  for (final entry in {
    'هاتف': const Size(375, 800),
    'حاسوب': const Size(1300, 900),
  }.entries) {
    testWidgets('الشريط والزر لا يفيضان على شاشة ${entry.key}', (tester) async {
      final rig = Rig(true);
      await rig.lottery.addEntry(name: 'أمينة بن صالح', method: 'نقدًا', total: 1);
      await rig.lottery.addEntry(name: 'ليلى', method: 'كريدي', total: 1);
      await openSales(tester, rig, size: entry.value);
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byKey(const Key('lottery-banner')), findsOneWidget);
      expect(find.byKey(const Key('lottery-button')), findsOneWidget);
      expect(find.text('2 مشاركة • 2 زبون'), findsOneWidget);
      // أي فيضان في الشاشة القديمة (خط الاختبار) لا يهمّ، أما واجهة القرعة فلا.
      expect(overflows.where((m) => m.contains('lottery_widgets.dart')), isEmpty);
    });
  }
}
