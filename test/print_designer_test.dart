import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taha_boutique/features/inventory/domain/models/product_model.dart';
import 'package:taha_boutique/features/sales/domain/models/sale_model.dart';
import 'package:taha_boutique/features/settings/data/print_design_repository.dart';
import 'package:taha_boutique/features/settings/domain/models/print_design.dart';
import 'package:taha_boutique/features/settings/presentation/screens/print_designer_screen.dart';

class _FakeDesign extends PrintDesignNotifier {
  _FakeDesign(this.initial);
  final PrintDesign initial;
  PrintDesign? saved;

  @override
  PrintDesign build() => initial;

  @override
  void save(PrintDesign design) {
    saved = design;
    state = design;
  }
}

final _product = Product(
  id: 'p1',
  name: 'عباية سوداء مطرّزة',
  barcode: '6130123456789',
  purchasePrice: 2000,
  sellPrice: 4500,
  quantity: 5,
  minQuantity: 1,
);

final _sale = Sale(
  id: 'a1b2c3d4-0000-0000-0000-000000000000',
  items: [SaleItem(product: _product, quantity: 1, unitPrice: 4500)],
  totalAmount: 4500,
  discount: 0,
  tax: 0,
  paymentMethod: 'نقدًا',
  timestamp: DateTime(2026, 12, 8, 10, 30),
  cashierId: 'u1',
  customerName: 'أمينة بن صالح',
  customerIsVip: true,
);

String _logo() {
  final image = img.Image(width: 300, height: 110);
  img.fill(image, color: img.ColorRgb8(255, 255, 255));
  img.fillCircle(image, x: 55, y: 55, radius: 48, color: img.ColorRgb8(20, 20, 20));
  img.fillRect(image, x1: 120, y1: 35, x2: 290, y2: 75, color: img.ColorRgb8(60, 60, 60));
  return base64Encode(img.encodePng(image));
}

Future<void> _fonts() async {
  final amiri = FontLoader('Amiri')
    ..addFont(rootBundle.load('assets/fonts/Amiri-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Amiri-Bold.ttf'));
  await amiri.load();
  final root = Platform.environment['FLUTTER_ROOT'] ?? 'C:/src/flutter';
  final icons = File(
      '$root/bin/cache/artifacts/material_fonts/materialicons-regular.otf');
  if (icons.existsSync()) {
    final loader = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
    await loader.load();
  }
}

Future<_FakeDesign> _pump(WidgetTester tester, DesignTarget target,
    PrintDesign initial, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final fake = _FakeDesign(initial);
  await tester.pumpWidget(ProviderScope(
    overrides: [printDesignProvider.overrideWith(() => fake)],
    child: RepaintBoundary(
      key: const ValueKey('shot'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'Amiri', useMaterial3: true),
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: PrintDesignerScreen(
          target: target,
          sampleSale: _sale,
          sampleProduct: _product,
          livePreview: false,
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  // فكّ صورة الشعار يحتاج وقتاً حقيقياً.
  await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
  await tester.pumpAndSettle();
  return fake;
}

/// سحب بالإصبع مع إطارات بين الحركات كما على هاتف حقيقي.
Future<void> _touchDrag(WidgetTester tester, Finder f, Offset by) async {
  final g = await tester.startGesture(tester.getCenter(f),
      kind: ui.PointerDeviceKind.touch);
  await tester.pump();
  for (var i = 0; i < 6; i++) {
    await g.moveBy(by / 6);
    await tester.pump();
  }
  await g.up();
  await tester.pumpAndSettle();
}

Future<void> _shot(WidgetTester tester, String path) async {
  final boundary = tester
      .renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory('build').createSync(recursive: true);
    File(path).writeAsBytesSync(data!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(_fonts);

  testWidgets('التيكت على الهاتف: سحب بالإصبع يحرّك الكتابة لا الصفحة',
      (tester) async {
    final fake = await _pump(tester, DesignTarget.ticket,
        PrintDesign(logo: _logo()), const Size(390, 900));
    // أول فتح: نقطة بداية تشبه التيكت القديم.
    expect(find.byKey(const ValueKey('item-name')), findsOneWidget);
    expect(find.byKey(const ValueKey('item-barcode')), findsOneWidget);

    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
    final before = tester.getTopLeft(find.byKey(const ValueKey('item-price')));
    await _touchDrag(
        tester, find.byKey(const ValueKey('item-price')), const Offset(-90, -40));
    final after = tester.getTopLeft(find.byKey(const ValueKey('item-price')));
    expect(after.dx, lessThan(before.dx - 60));
    expect(after.dy, lessThan(before.dy - 20));
    expect(scroll.position.pixels, 0, reason: 'الصفحة لم تتحرّك');

    // كتابة جديدة بمعلومة تُملأ تلقائياً.
    await tester.tap(find.text('إضافة كتابة'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'اكتب هنا'), 'تخفيض ');
    await tester.tap(find.widgetWithText(ActionChip, 'السعر'));
    await tester.pumpAndSettle();
    expect(find.text('تخفيض 4500.00 DA'), findsOneWidget);

    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    await _shot(tester, 'build/designer_ticket.png');

    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    final saved = fake.saved!;
    expect(saved.ticket.enabled, isTrue);
    final price = saved.ticket.items.firstWhere((i) => i.id == 'price');
    expect(price.x, lessThan(0.5));
    expect(saved.ticket.items.map((i) => i.text), contains('تخفيض [السعر]'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('الوصل على الحاسوب: سحب بالفأرة وإظهار الشعار', (tester) async {
    final fake = await _pump(
      tester,
      DesignTarget.receipt,
      PrintDesign(
        logo: _logo(),
        receipt: ReceiptDesign(
          header: ReceiptDesign.classicHeader.copyWith(heightMm: 60, items: [
            const DesignItem(
                id: 'logo', type: DesignItemType.logo, x: 0.5, y: 0, size: 0.5),
            ...ReceiptDesign.classicHeader.items.map((i) => switch (i.id) {
                  'store' => i.copyWith(y: 0.32),
                  'title' => i.copyWith(y: 0.47),
                  _ => i,
                }),
          ]),
        ),
      ),
      const Size(1280, 900),
    );
    expect(find.text('محل طه للألبسة النسائية'), findsWidgets);
    expect(find.byType(Image), findsWidgets);

    final info = find.byKey(const ValueKey('item-info'));
    final g = await tester.startGesture(tester.getCenter(info),
        kind: ui.PointerDeviceKind.mouse);
    await tester.pump();
    for (var i = 0; i < 5; i++) {
      await g.moveBy(const Offset(-30, 0));
      await tester.pump();
    }
    await g.up();
    await tester.pumpAndSettle();

    // الضغط يختار الكتابة ويُظهر خصائصها.
    expect(find.text('الكتابة المختارة'), findsOneWidget);
    await tester.tap(find.byTooltip('أكبر'));
    await tester.pumpAndSettle();
    await _shot(tester, 'build/designer_receipt.png');

    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    final header = fake.saved!.receipt.header;
    final saved = header.items.firstWhere((i) => i.id == 'info');
    expect(saved.x, lessThan(0.9));
    expect(saved.fontPt, 9);
    expect(header.heightMm, 60);
    expect(fake.saved!.receipt.enabled, isFalse, reason: 'لم يُفعَّل بعد');
    expect(tester.takeException(), isNull);
  });
}
