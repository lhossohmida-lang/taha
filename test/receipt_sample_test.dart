import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/inventory/domain/models/product_model.dart';
import 'package:taha_boutique/features/inventory/utils/print_helper.dart';
import 'package:taha_boutique/features/sales/domain/models/sale_model.dart';
import 'package:taha_boutique/shared/utils/receipt_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('يولّد وصل بيع عربي صالح', () async {
    Product p(String name, double price) => Product(
          id: name,
          name: name,
          barcode: '123456',
          purchasePrice: price / 2,
          sellPrice: price,
          quantity: 10,
          minQuantity: 1,
        );

    final sale = Sale(
      id: 'a1b2c3d4-0000-0000-0000-000000000000',
      items: [
        SaleItem(product: p('فستان سهرة أحمر', 4500), quantity: 1, unitPrice: 4500),
        SaleItem(product: p('حجاب حرير', 1200), quantity: 3, unitPrice: 1100),
        SaleItem(product: p('بلوزة صيفية', 2300), quantity: 2, unitPrice: 2300),
      ],
      totalAmount: 12200,
      discount: 500,
      tax: 0,
      paymentMethod: 'نقدًا',
      timestamp: DateTime(2026, 8, 2, 14, 35),
      cashierId: 'u1',
      customerName: 'أمينة بن صالح',
      customerIsVip: true,
    );

    final bytes = await ReceiptService.buildReceipt(sale);
    Directory('build').createSync(recursive: true);
    File('build/receipt_sample.pdf').writeAsBytesSync(bytes);

    expect(bytes.length, greaterThan(2000));

    final voucher = await ReceiptService.buildReceipt(
      sale,
      title: 'وصل حجز (فارسمون)',
      extraTotals: const [
        MapEntry('العربون المدفوع (د.ج)', '3000.00'),
        MapEntry('الباقي (د.ج)', '9200.00'),
      ],
    );
    File('build/voucher_sample.pdf').writeAsBytesSync(voucher);
  });

  test('يولّد تيكت باركود صالح', () async {
    final ticket = await PrintHelper.buildBarcodeTicket(Product(
      id: '1',
      name: 'فستان سهرة أحمر مطرّز',
      barcode: '6130123456789',
      purchasePrice: 2000,
      sellPrice: 4500,
      quantity: 5,
      minQuantity: 1,
    ));
    File('build/ticket_sample.pdf').writeAsBytesSync(ticket);
    expect(ticket.length, greaterThan(1000));
  });
}
