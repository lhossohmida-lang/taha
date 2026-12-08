import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/credit/domain/models/credit_account_model.dart';
import 'package:taha_boutique/features/credit/presentation/providers/credit_provider.dart';
import 'package:taha_boutique/features/credit/presentation/screens/credit_accounts_screen.dart';
import 'package:taha_boutique/features/inventory/domain/models/product_model.dart';
import 'package:taha_boutique/features/reports/presentation/screens/product_history_screen.dart';
import 'package:taha_boutique/features/reservations/domain/models/reservation_model.dart';
import 'package:taha_boutique/features/reservations/presentation/providers/reservation_provider.dart';
import 'package:taha_boutique/features/reservations/presentation/screens/reservations_screen.dart';
import 'package:taha_boutique/features/sales/domain/models/sale_model.dart';
import 'package:taha_boutique/shared/services/receipt_lookup.dart';

SaleItem _item(String name, double price) => SaleItem(
      product: Product(
          id: name,
          name: name,
          barcode: '1',
          purchasePrice: 1,
          sellPrice: price,
          quantity: 1,
          minQuantity: 1),
      quantity: 2,
      unitPrice: price,
    );

final _sale = Sale(
  id: 'a1b2c3d4-x',
  items: [_item('فستان سهرة طويل جداً بأكمام مطرّزة وحزام', 4500), _item('حجاب', 900)],
  totalAmount: 10800,
  discount: 0,
  tax: 0,
  paymentMethod: 'كريدي',
  timestamp: DateTime(2026, 8, 2, 14, 35),
  cashierId: 'u',
  customerName: 'أمينة',
  creditAccountId: 'acc',
);

Reservation _reservation(String id, String name, String status) => Reservation(
      id: id,
      customerName: name,
      phoneNumber: '0550',
      items: [_item('عباية $name', 3000)],
      depositAmount: 1000,
      totalAmount: 6000,
      status: status,
      createdAt: DateTime(2026, 8, 1),
    );

Future<void> _phone(WidgetTester tester, Widget screen,
    {Sale? sale, List<Reservation> reservations = const []}) async {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      saleByIdProvider.overrideWith((ref, id) => Stream.value(sale)),
      creditAccountsProvider.overrideWith((ref) => Stream.value([
            CreditAccount(
                id: 'acc',
                customerName: 'أمينة بن صالح',
                phoneNumber: '',
                totalDebt: 20000,
                paidAmount: 5000,
                createdAt: DateTime(2026)),
          ])),
      reservationsProvider
          .overrideWith((ref) => Stream.value(reservations)),
    ],
    child: MaterialApp(
      home: Directionality(textDirection: TextDirection.rtl, child: screen),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('وصل كريدي: المنتجات مع صاحبها وباقي حسابه', (tester) async {
    await _phone(tester, const CreditAccountsScreen(receiptId: 'a1b2c3d4-x'),
        sale: _sale);
    expect(find.text('أمينة بن صالح'), findsWidgets);
    expect(find.text('حجاب'), findsOneWidget);
    expect(find.textContaining('15000.00'), findsWidgets);
    expect(find.text('إرجاع أو استبدال'), findsOneWidget);
  });

  testWidgets('وصل فارسمون: حجزه وحده مفتوحاً', (tester) async {
    await _phone(
      tester,
      const ReservationsScreen(receiptId: 'r2'),
      reservations: [
        _reservation('r1', 'سعاد', 'active'),
        _reservation('r2', 'نادية', 'completed'),
      ],
    );
    expect(find.text('نادية'), findsOneWidget);
    expect(find.text('سعاد'), findsNothing);
    expect(find.text('- عباية نادية (2)'), findsOneWidget);
    expect(find.text('إرجاع أو استبدال'), findsOneWidget);

    await tester.tap(find.text('إظهار الكل'));
    await tester.pumpAndSettle();
    expect(find.text('سعاد'), findsOneWidget);
  });

  testWidgets('وصل بيع: منتجاته مع الإرجاع والاستبدال', (tester) async {
    await _phone(tester, const ProductHistoryScreen(saleId: 'a1b2c3d4-x'),
        sale: _sale);
    expect(find.text('حجاب'), findsOneWidget);
    expect(find.text('إرجاع المنتج'), findsOneWidget);
    expect(find.text('استبدال'), findsOneWidget);
  });
}
