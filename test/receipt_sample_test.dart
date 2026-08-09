import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/inventory/domain/models/product_model.dart';
import 'package:taha_boutique/features/inventory/utils/print_helper.dart';
import 'package:taha_boutique/features/sales/domain/models/sale_model.dart';
import 'package:taha_boutique/features/settings/domain/models/print_settings.dart';
import 'package:taha_boutique/shared/utils/receipt_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const settings = PrintSettings();

  Product p(String name, double price) => Product(
        id: name,
        name: name,
        barcode: '6130123456789',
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

  test('الوصل بعرض الورق المضبوط وطوله محسوب من المحتوى', () async {
    final doc = await ReceiptService.buildReceipt(sale, settings: settings);

    Directory('build').createSync(recursive: true);
    File('build/receipt_sample.pdf').writeAsBytesSync(doc.bytes);

    // العرض يطابق الإعداد بالضبط
    expect(doc.widthMm, closeTo(settings.receiptWidthMm, 0.1));

    // الطول محسوب لا لانهائي — شرط ضبط الورق في الدرايفر
    expect(doc.format.height.isFinite, isTrue);
    expect(doc.heightMm, greaterThan(40));
    expect(doc.heightMm, lessThan(200));

    // ignore: avoid_print
    print('الوصل: ${doc.widthMm.toStringAsFixed(1)} × '
        '${doc.heightMm.toStringAsFixed(1)} مم');
  });

  test('طول الوصل ينمو مع عدد المنتجات ولا يبقى ثابتاً', () async {
    final short = await ReceiptService.buildReceipt(
      Sale(
        id: 'x',
        items: [SaleItem(product: p('منتج', 100), quantity: 1, unitPrice: 100)],
        totalAmount: 100,
        discount: 0,
        tax: 0,
        paymentMethod: 'نقدًا',
        timestamp: DateTime(2026, 8, 2),
        cashierId: 'u1',
      ),
      settings: settings,
    );
    final long = await ReceiptService.buildReceipt(sale, settings: settings);

    expect(long.format.height, greaterThan(short.format.height));

    // ignore: avoid_print
    print('منتج واحد: ${short.heightMm.toStringAsFixed(1)} مم  •  '
        'ثلاثة منتجات: ${long.heightMm.toStringAsFixed(1)} مم');
  });

  test('الملصق بمقاس 40×20 مم بالضبط', () async {
    final ticket = await PrintHelper.buildBarcodeTicket(
      p('فستان سهرة أحمر مطرّز', 4500),
      settings: settings,
    );

    File('build/ticket_sample.pdf').writeAsBytesSync(ticket.bytes);

    expect(ticket.widthMm, closeTo(40, 0.1));
    expect(ticket.heightMm, closeTo(20, 0.1));

    // ignore: avoid_print
    print('الملصق: ${ticket.widthMm.toStringAsFixed(1)} × '
        '${ticket.heightMm.toStringAsFixed(1)} مم');
  });

  test('تغيير الإعدادات ينعكس على المقاس فعلياً', () async {
    const custom = PrintSettings(
      receiptWidthMm: 58,
      ticketWidthMm: 50,
      ticketHeightMm: 25,
    );

    final receipt = await ReceiptService.buildReceipt(sale, settings: custom);
    final ticket = await PrintHelper.buildBarcodeTicket(p('منتج', 100), settings: custom);

    expect(receipt.widthMm, closeTo(58, 0.1));
    expect(ticket.widthMm, closeTo(50, 0.1));
    expect(ticket.heightMm, closeTo(25, 0.1));
  });
}
