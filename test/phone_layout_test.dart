import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/cashbox/domain/models/cash_transaction_model.dart';
import 'package:taha_boutique/features/cashbox/presentation/providers/cashbox_provider.dart';
import 'package:taha_boutique/features/cashbox/presentation/screens/cashbox_screen.dart';
import 'package:taha_boutique/features/inventory/domain/models/product_model.dart';
import 'package:taha_boutique/features/inventory/presentation/providers/inventory_provider.dart';
import 'package:taha_boutique/features/inventory/presentation/screens/inventory_screen.dart';
import 'package:taha_boutique/features/reservations/domain/models/reservation_model.dart';
import 'package:taha_boutique/features/reservations/presentation/providers/reservation_provider.dart';
import 'package:taha_boutique/features/reservations/presentation/screens/reservations_screen.dart';
import 'package:taha_boutique/features/sales/domain/models/sale_model.dart';

Product _p(String name, {int qty = 12}) => Product(
      id: name,
      name: name,
      barcode: '61301234',
      purchasePrice: 2000,
      sellPrice: 3600,
      quantity: qty,
      minQuantity: 1,
      category: 'أخرى',
    );

final _boundary = GlobalKey();

Future<void> _pump(WidgetTester tester, Widget screen,
    {double width = 360, List<Override> overrides = const []}) async {
  tester.view.physicalSize = Size(width, 760);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.runAsync(() async {
    final loader = FontLoader('Tajawal')
      ..addFont(rootBundle.load('assets/fonts/Tajawal-Regular.ttf'));
    await loader.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });
  await tester.pumpWidget(ProviderScope(
    overrides: overrides,
    child: RepaintBoundary(
      key: _boundary,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'Tajawal'),
        home: Directionality(textDirection: TextDirection.rtl, child: screen),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

/// صورة للنظر إليها: `build/phone/<name>.png`.
Future<void> _shot(WidgetTester tester, String name) async {
  await tester.runAsync(() async {
    final render = _boundary.currentContext!.findRenderObject()!
        as RenderRepaintBoundary;
    final image = await render.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/phone/$name.png')..createSync(recursive: true);
    file.writeAsBytesSync(data!.buffer.asUint8List());
  });
}

void main() {
  final products = [
    _p('شملة'),
    _p('عباية سهرة طويلة بأكمام مطرّزة وحزام ذهبي', qty: 1),
  ];

  testWidgets('المخزون في الهاتف: الكتابة في سطر لا حرفاً تحت حرف',
      (tester) async {
    await _pump(tester, const InventoryScreen(), overrides: [
      inventoryProvider.overrideWith((ref) => Stream.value(products)),
    ]);
    await _shot(tester, 'inventory');
    final subtitle = find.textContaining('السعر: 3600').first;
    expect(tester.getSize(subtitle).height, lessThan(45));
    expect(find.byTooltip('طباعة التيكت'), findsNWidgets(2));
    expect(find.byTooltip('نقل إلى المخزون الخاص'), findsNWidgets(2));
  });

  testWidgets('المخزون في الحاسوب كما كان: الأزرار بجانب الاسم',
      (tester) async {
    await _pump(tester, const InventoryScreen(), width: 1200, overrides: [
      inventoryProvider.overrideWith((ref) => Stream.value(products)),
    ]);
    final name = tester.getCenter(find.text('شملة'));
    final print = tester.getCenter(find.byTooltip('طباعة التيكت').first);
    expect((name.dy - print.dy).abs(), lessThan(30));
  });

  testWidgets('الصندوق في الهاتف', (tester) async {
    await _pump(tester, const CashboxScreen(), overrides: [
      cashTransactionsProvider.overrideWith((ref) => Stream.value([
            CashTransaction(
              id: 't',
              type: 'Income',
              amount: 12500,
              note: 'دفعة فارسمون: أمينة بن صالح',
              timestamp: DateTime(2026, 12, 24, 10),
              userId: 'u',
            ),
          ])),
    ]);
    await _shot(tester, 'cashbox');
    expect(find.textContaining('12500.00'), findsWidgets);
  });

  testWidgets('الفارسمون في الهاتف: دفعة ثم رفض مبلغ أكبر من الباقي',
      (tester) async {
    await _pump(tester, const ReservationsScreen(), overrides: [
      reservationsProvider.overrideWith((ref) => Stream.value([
            Reservation(
              id: 'r1',
              customerName: 'أمينة بن صالح',
              phoneNumber: '0550123456',
              items: [
                SaleItem(product: _p('شملة'), quantity: 1, unitPrice: 2500)
              ],
              depositAmount: 1000,
              paidAmount: 1500,
              totalAmount: 2500,
              createdAt: DateTime(2026, 12, 1),
              stockTaken: true,
              payments: [
                ReservationPayment(
                    id: 'a', amount: 1000, at: DateTime(2026, 12, 1, 10)),
                ReservationPayment(
                    id: 'b', amount: 500, at: DateTime(2026, 12, 8, 16)),
              ],
            ),
          ])),
    ]);
    await tester.tap(find.text('أمينة بن صالح'));
    await tester.pumpAndSettle();
    await _shot(tester, 'reservation');
    expect(find.text('المدفوع: 1500.00 د.ج'), findsOneWidget);
    expect(find.textContaining('500.00 د.ج • 2026-12-08'), findsOneWidget);

    await tester.tap(find.text('تسجيل دفعة'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const Key('reservation-pay-amount')), '1200');
    await tester.tap(find.text('تسجيل'));
    await tester.pumpAndSettle();
    expect(find.textContaining('أكبر من الباقي'), findsOneWidget);
    await _shot(tester, 'payment');
  });
}
