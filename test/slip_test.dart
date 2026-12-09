import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/inventory/domain/models/product_model.dart';
import 'package:taha_boutique/features/sales/domain/models/sale_model.dart';
import 'package:taha_boutique/features/settings/domain/models/print_settings.dart';
import 'package:taha_boutique/shared/services/slip.dart';
import 'package:taha_boutique/shared/utils/receipt_service.dart';

Product _p(String name, double price) => Product(
    id: name,
    name: name,
    barcode: '',
    purchasePrice: 1000,
    sellPrice: price,
    quantity: 5,
    minQuantity: 1);

Sale _sale({String payment = 'نقدًا', double total = 9000, double discount = 0}) =>
    Sale(
      id: 'a1b2c3d4-9f00-4000-8000-000000000000',
      items: [
        SaleItem(product: _p('روب حجاب كلوش', 4500), quantity: 2, unitPrice: 4500),
      ],
      totalAmount: total,
      discount: discount,
      tax: 0,
      paymentMethod: payment,
      timestamp: DateTime(2026, 12, 1, 10),
      cashierId: 'u',
      customerName: 'أمينة',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('وصل الاستبدال', () {
    final sale = _sale();

    test('البديل أغلى: الزبونة تدفع الفرق، ويُذكر المنتج الذي حلّ محلّه', () {
      final slip = Slip.exchange(
        sale: sale,
        old: sale.items.first,
        newProduct: _p('فستان سهرة', 5200),
        quantity: 1,
        newUnitPrice: 5200,
      );
      expect(slip.title, Slip.exchangeTitle);
      expect(slip.lines.single.name, 'فستان سهرة');
      expect(slip.notes.single, contains('روب حجاب كلوش'));
      expect(slip.total, 5200);
      final extra = {for (final e in slip.extra) e.key: e.value};
      expect(extra['ثمن المنتج القديم (د.ج)'], '4500.00');
      expect(extra['تدفع الزبونة (د.ج)'], '700.00');
    });

    test('البديل أرخص: يُردّ للزبونة الفرق', () {
      final slip = Slip.exchange(
        sale: sale,
        old: sale.items.first,
        newProduct: _p('حجاب', 4000),
        quantity: 2,
        newUnitPrice: 4000,
      );
      final extra = {for (final e in slip.extra) e.key: e.value};
      expect(extra['نرجع للزبونة (د.ج)'], '1000.00');
      expect(extra.containsKey('تدفع الزبونة (د.ج)'), isFalse);
    });

    test('بالمثل: لا مبلغ يُدفع ولا يُردّ', () {
      final slip = Slip.exchange(
        sale: sale,
        old: sale.items.first,
        newProduct: _p('روب آخر', 4500),
        quantity: 1,
        newUnitPrice: 4500,
      );
      expect(slip.extra.map((e) => e.key), contains('لا فرق في السعر'));
    });
  });

  group('وصل الإرجاع', () {
    test('نقدي: يُردّ المبلغ كاملاً', () {
      final slip = Slip.refund(sale: _sale(), index: 0, quantity: 1, cashBack: 4500);
      expect(slip.title, Slip.refundTitle);
      expect(slip.totalLabel, 'المبلغ المسترجع (د.ج)');
      expect(slip.total, 4500);
      expect(slip.extra, isEmpty);
    });

    test('مع تخفيض: يُردّ ما دُفع فعلاً لا سعر القطعة', () {
      // 9000 قبل التخفيض، دفعت 8000: القطعة بـ4000 لا 4500.
      final slip = Slip.refund(
          sale: _sale(total: 8000, discount: 1000),
          index: 0,
          quantity: 1,
          cashBack: 4000);
      expect(slip.total, 4000);
    });

    test('كريدي: يُنقص من الدين، والنقد ما زاد فقط', () {
      final slip = Slip.refund(
          sale: _sale(payment: 'كريدي'), index: 0, quantity: 1, cashBack: 500);
      expect(slip.totalLabel, 'خصم من الدين (د.ج)');
      expect(slip.notes.single, contains('دين'));
      expect(slip.extra.single.key, 'نقد مسترجع (د.ج)');
      expect(slip.extra.single.value, '500.00');
    });
  });

  test('يسافر كاملاً مع أمر الطباعة من الهاتف إلى الحاسوب', () {
    final sale = _sale();
    final slip = Slip.exchange(
      sale: sale,
      old: sale.items.first,
      newProduct: _p('فستان سهرة', 5200),
      quantity: 1,
      newUnitPrice: 5200,
    );
    final back = Slip.fromMap(slip.toMap());
    expect(back.toMap(), slip.toMap());
    expect(back.saleId, sale.id);
    expect(back.customer, 'أمينة');
    // فاتورة الباركود هي الأصلية، فمسحه يفتحها.
    expect(ReceiptService.invoiceNumber(back.toSale()),
        ReceiptService.invoiceNumber(sale));
  });

  test('الوصلان يُبنيان ويُحفظان للمعاينة', () async {
    final sale = _sale();
    Directory('build').createSync(recursive: true);
    final slips = {
      'exchange': Slip.exchange(
        sale: sale,
        old: sale.items.first,
        newProduct: _p('فستان سهرة طويل بأكمام واسعة', 5200),
        quantity: 1,
        newUnitPrice: 5200,
      ),
      'refund': Slip.refund(
          sale: _sale(payment: 'كريدي'), index: 0, quantity: 1, cashBack: 500),
    };
    for (final entry in slips.entries) {
      final s = entry.value;
      final doc = await ReceiptService.buildReceipt(
        s.toSale(),
        settings: const PrintSettings(),
        title: s.title,
        extraTotals: s.extra,
        notes: s.notes,
        totalLabel: s.totalLabel,
        showSubtotal: false,
      );
      expect(doc.bytes, isNotEmpty);
      File('build/slip_${entry.key}.pdf').writeAsBytesSync(doc.bytes);
    }
  });
}
