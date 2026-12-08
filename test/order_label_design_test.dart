import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taha_boutique/features/inventory/domain/models/product_model.dart';
import 'package:taha_boutique/features/orders/domain/models/order_model.dart';
import 'package:taha_boutique/features/orders/utils/order_label_service.dart';
import 'package:taha_boutique/features/sales/domain/models/sale_model.dart';
import 'package:taha_boutique/features/settings/data/print_design_repository.dart';
import 'package:taha_boutique/features/settings/domain/models/print_design.dart';
import 'package:taha_boutique/features/settings/domain/models/print_settings.dart';
import 'package:taha_boutique/features/settings/presentation/screens/print_designer_screen.dart';

class _FakeDesign extends PrintDesignNotifier {
  PrintDesign? saved;

  @override
  PrintDesign build() => const PrintDesign();

  @override
  void save(PrintDesign design) {
    saved = design;
    state = design;
  }
}

StoreOrder _order({int lines = 2}) => StoreOrder(
      id: 'o1',
      orderNumber: 'TB-2026-0001',
      type: 'purchase',
      customer: const OrderCustomer(
        fullName: 'أمينة بن صالح',
        phone: '0551234567',
        wilaya: 'باتنة',
        address: 'عين التوتة — حي النصر',
      ),
      items: [
        for (var i = 0; i < lines; i++)
          const OrderItem(
              productId: '1',
              name: 'روب حجاب كلوش',
              price: 4500,
              qty: 1,
              size: '44',
              color: 'كحلي'),
      ],
      subtotal: 6900,
      total: 6900,
      deposit: const OrderDeposit(required: 1000, status: 'unpaid'),
      status: 'pending',
      createdAt: DateTime(2026, 12, 8, 10, 30),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const settings = PrintSettings();

  // خط الاختبار الافتراضي أعرض من الحقيقي فيُظهر فيضاً لا يحدث على الجهاز.
  setUpAll(() => (FontLoader('Amiri')
        ..addFont(rootBundle.load('assets/fonts/Amiri-Regular.ttf'))
        ..addFont(rootBundle.load('assets/fonts/Amiri-Bold.ttf')))
      .load());

  test('تصميم محفوظ من إصدار قديم يبقى صالحاً، والملصق متوقّف', () {
    final old = PrintDesign.fromMap({
      'receipt': {'enabled': true},
      'logo': '',
    });
    expect(old.label.enabled, isFalse);
    expect(old.label.header.items, isNotEmpty);

    final changed = old.copyWith(
        label: old.label.copyWith(enabled: true, font: 'cairo'));
    final back = PrintDesign.fromJson(changed.toJson());
    expect(back.label.enabled, isTrue);
    expect(back.label.font, 'cairo');
    expect(back.receipt.enabled, isTrue);
  });

  test('الباركود لا يختفي، وسطر بمعلومة فارغة لا يُطبع', () {
    const empty = LabelDesign(footer: DesignZone(heightMm: 20));
    expect(empty.footerWithBarcode.map((i) => i.type),
        contains(DesignItemType.barcode));

    final values = OrderLabelService.designValues(_order());
    expect(fillTemplate('ملاحظة: [${LabelField.notes}]', values), isEmpty);
    expect(fillTemplate('[${LabelField.fullAddress}]', values),
        'باتنة — عين التوتة — حي النصر');
    expect(fillTemplate('[${LabelField.deposit}]', values),
        'عربون مطلوب: 1000.00');
  });

  test('الرأس والأسفل لا يتجاوزان ملصقاً صغيراً', () {
    const small = PrintSettings(orderLabelHeightMm: 80);
    final h = OrderLabelService.zoneHeights(const LabelDesign(), small);
    expect(h.header + h.footer, lessThanOrEqualTo(80 - 8 - 18 + 0.001));
  });

  test('ملصق مصمَّم بنفس مقاس الورق', () async {
    Directory('build').createSync(recursive: true);
    final doc = await OrderLabelService.build(
      _order(),
      settings: settings,
      design: const PrintDesign(label: LabelDesign(enabled: true)),
    );
    expect(doc.widthMm, closeTo(100, 0.1));
    expect(doc.heightMm, closeTo(150, 0.1));
    File('build/label_designed.pdf').writeAsBytesSync(doc.bytes);

    final classic =
        await OrderLabelService.build(_order(), settings: settings);
    File('build/label_classic.pdf').writeAsBytesSync(classic.bytes);
  });

  testWidgets('مصمّم الملصق: إضافة كتابة وحفظها', (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final fake = _FakeDesign();
    final product = Product(
        id: 'p',
        name: 'x',
        barcode: '1',
        purchasePrice: 1,
        sellPrice: 2,
        quantity: 1,
        minQuantity: 1);

    await tester.pumpWidget(ProviderScope(
      overrides: [printDesignProvider.overrideWith(() => fake)],
      child: MaterialApp(
        theme: ThemeData(fontFamily: 'Amiri'),
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: PrintDesignerScreen(
          target: DesignTarget.label,
          sampleSale: Sale(
              id: 's',
              items: const [],
              totalAmount: 0,
              discount: 0,
              tax: 0,
              paymentMethod: '',
              timestamp: DateTime(2026),
              cashierId: ''),
          sampleProduct: product,
          sampleOrder: _order(),
          livePreview: false,
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('تصميم ملصق الطلبية'), findsOneWidget);
    expect(find.byKey(const ValueKey('item-name')), findsOneWidget);
    expect(find.text('أمينة بن صالح'), findsOneWidget);

    await tester.tap(find.text('أسفل الملصق').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('إضافة كتابة'));
    await tester.pumpAndSettle();
    // الملصق طويل: خصائص العنصر تحت مساحة الأسفل.
    final page = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
        find.widgetWithText(TextField, 'اكتب هنا'), 200,
        scrollable: page);
    await tester.enterText(
        find.widgetWithText(TextField, 'اكتب هنا'), 'شكراً لطلبك');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byType(SwitchListTile), -200,
        scrollable: page);
    await tester.ensureVisible(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    final saved = fake.saved!.label;
    expect(saved.enabled, isTrue);
    expect(saved.footer.items.map((i) => i.text), contains('شكراً لطلبك'));
    expect(saved.footer.items.map((i) => i.type),
        contains(DesignItemType.barcode));
    // لم يمسّ تصميم الوصل.
    expect(fake.saved!.receipt.footer.items.map((i) => i.text),
        isNot(contains('شكراً لطلبك')));
    expect(tester.takeException(), isNull);
  });
}
