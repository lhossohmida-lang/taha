import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/inventory/domain/models/product_model.dart';
import 'package:taha_boutique/features/reports/domain/report_math.dart';
import 'package:taha_boutique/features/sales/domain/models/sale_model.dart';
import 'package:taha_boutique/features/sales/domain/refund_math.dart';

Product _p(String id, double buy) => Product(
      id: id,
      name: id,
      barcode: id,
      purchasePrice: buy,
      sellPrice: buy * 2,
      quantity: 10,
      minQuantity: 1,
    );

SaleItem _line(String id, {double buy = 600, double price = 1000}) =>
    SaleItem(product: _p(id, buy), quantity: 1, unitPrice: price);

Sale _sale(
  List<SaleItem> items, {
  double? total,
  String method = 'نقدًا',
  DateTime? at,
  String? account,
}) =>
    Sale(
      id: 'sale0001',
      items: items,
      totalAmount: total ?? items.fold(0.0, (a, i) => a + i.total),
      discount: 0,
      tax: 0,
      paymentMethod: method,
      timestamp: at ?? DateTime(2026, 12, 1, 10),
      cashierId: 'u',
      creditAccountId: account,
    );

final _day1 = (DateTime(2026, 12, 1), DateTime(2026, 12, 1, 23, 59, 59));
final _day2 = (DateTime(2026, 12, 2), DateTime(2026, 12, 2, 23, 59, 59));

ReportTotals _totals(
        List<Sale> sales, List<Map<String, dynamic>> cash, (DateTime, DateTime) r) =>
    computeTotals(sales: sales, cash: cash, start: r.$1, end: r.$2);

void main() {
  group('قيمة الإرجاع', () {
    test('بلا تخفيض = سعر القطعة', () {
      expect(refundValue(_sale([_line('a'), _line('b')]), 0, 1), 1000);
    });

    test('مع تخفيض يُرجَع ما دُفع فعلاً لا سعر القطعة', () {
      final s = _sale([_line('a'), _line('b')], total: 1500);
      expect(refundValue(s, 0, 1), 750);
    });

    test('آخر قطعة تُرجع المتبقّي بالضبط', () {
      expect(refundValue(_sale([_line('a')], total: 749.99), 0, 1), 749.99);
    });

    test('كريدي: لا نقد ما دامت لم تدفع أكثر من دينها الجديد', () {
      expect(creditCashBack(totalDebt: 3000, paid: 1000, value: 1500), 0);
      expect(creditCashBack(totalDebt: 3000, paid: 2500, value: 1500), 1000);
      expect(creditCashBack(totalDebt: 1000, paid: 1000, value: 1000), 1000);
    });
  });

  group('مداخيل الفترة', () {
    test('فاتورة الكريدي لا تُحسب قبل الدفع', () {
      final s = _sale([_line('a')], method: 'كريدي', account: 'acc');
      final t = _totals([s], const [], _day1);
      expect(t.revenue, 0);
      expect(t.profit, 0);
    });

    test('دفعة الكريدي تُحسب يوم دفعها بنسبة ربحها', () {
      final s = _sale([_line('a')], method: 'كريدي', account: 'acc');
      final cash = [
        {
          'type': 'Income',
          'amount': 500,
          'note': 'دفعة من حساب كريدي: دفعة نقدية',
          'creditAccountId': 'acc',
          'timestamp': '2026-12-02T09:00:00',
        }
      ];
      expect(_totals([s], cash, _day1).revenue, 0);
      final t = _totals([s], cash, _day2);
      expect(t.revenue, 500);
      expect(t.cost, 300);
      expect(t.profit, 200);
    });

    test('الدفعة القديمة بلا معرّف حساب تُعرف بملاحظتها', () {
      expect(
          isCreditCollection(
              {'type': 'Income', 'note': 'دفعة أولى لكريدي مبيعات'}),
          isTrue);
      expect(isCreditCollection({'type': 'Income', 'note': 'إيداع'}), isFalse);
    });

    // بيعة 2000 من قطعتين، أُرجعت إحداهما: الفاتورة صارت 1000.
    Map<String, dynamic> refund(String at) => {
          'type': 'Refund',
          'amount': 1000,
          'adjRevenue': -1000,
          'adjCost': -600,
          'saleAt': '2026-12-01T10:00:00',
          'timestamp': at,
        };

    test('إرجاع في اليوم نفسه', () {
      final t = _totals(
          [_sale([_line('b')])], [refund('2026-12-01T15:00:00')], _day1);
      expect(t.revenue, 1000);
      expect(t.profit, 400);
    });

    test('إرجاع في يوم لاحق يُنقص يوم الإرجاع لا يوم البيع', () {
      final sales = [_sale([_line('b')])];
      final cash = [refund('2026-12-02T15:00:00')];
      expect(_totals(sales, cash, _day1).revenue, 2000);
      expect(_totals(sales, cash, _day2).revenue, -1000);
      expect(_totals(sales, cash, _day2).profit, -400);
    });

    test('إرجاع الفاتورة كلها (حُذفت) يبقي يوم البيع صحيحاً', () {
      final cash = [refund('2026-12-02T15:00:00')];
      expect(_totals(const [], cash, _day1).revenue, 1000);
      expect(_totals(const [], cash, _day2).revenue, -1000);
    });

    test('الربح يحسب التخفيض', () {
      final s = _sale([_line('a')], total: 900);
      expect(_totals([s], const [], _day1).profit, 300);
    });
  });
}
