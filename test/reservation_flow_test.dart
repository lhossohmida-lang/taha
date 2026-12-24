import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/cashbox/data/cashbox_repository.dart';
import 'package:taha_boutique/features/inventory/domain/models/product_model.dart';
import 'package:taha_boutique/features/reports/domain/report_math.dart';
import 'package:taha_boutique/features/reservations/data/reservation_repository.dart';
import 'package:taha_boutique/features/reservations/domain/models/reservation_model.dart';
import 'package:taha_boutique/features/sales/data/held_cart_repository.dart';
import 'package:taha_boutique/features/sales/data/sales_repository.dart';
import 'package:taha_boutique/features/sales/domain/models/sale_model.dart';

import 'support/mini_firestore.dart';

Product _product({double buy = 2000, double sell = 2500}) => Product(
      id: 'p1',
      name: 'عباية',
      barcode: '61301234',
      purchasePrice: buy,
      sellPrice: sell,
      quantity: 5,
      minQuantity: 1,
    );

void main() {
  late MiniFirestore db;
  late ReservationRepository repo;
  final product = _product();

  setUp(() {
    db = MiniFirestore();
    db.docs['stores/s/products/p1'] = {'name': 'عباية', 'quantity': 5};
    repo = ReservationRepository(db, storeId: 's');
  });

  num stock() => db['stores/s/products/p1']!['quantity'] as num;
  Reservation current([String id = 'r1']) =>
      Reservation.fromMap(id, db['stores/s/reservations/$id']!);

  ReportTotals totals({DateTime? from, DateTime? to}) => computeTotals(
        sales: [
          for (final e in db.under('stores/s/sales').entries)
            Sale(
              id: e.key,
              items: [
                for (final i in e.value['items'] as List) SaleItem.fromMap(i)
              ],
              totalAmount: (e.value['totalAmount'] as num).toDouble(),
              discount: 0,
              tax: 0,
              paymentMethod: e.value['paymentMethod'],
              timestamp: DateTime.parse(e.value['timestamp']),
              cashierId: '',
              reservationPaid: e.value['reservationPaid'] == true,
            ),
        ],
        cash: db.under('stores/s/cashbox_transactions').values.toList(),
        start: from ?? DateTime(2000),
        end: to ?? DateTime(2100),
      );

  double box() => db
      .under('stores/s/cashbox_transactions')
      .values
      .fold(0.0, (a, t) {
        final amount = (t['amount'] as num).toDouble();
        return t['type'] == 'Income' ? a + amount : a - amount;
      });

  Reservation draft({double deposit = 1000, Product? p, int qty = 1}) {
    final item = SaleItem(
        product: p ?? product,
        quantity: qty,
        unitPrice: (p ?? product).sellPrice);
    return Reservation(
      id: 'r1',
      customerName: 'أمينة',
      phoneNumber: '',
      items: [item],
      depositAmount: deposit,
      totalAmount: item.total,
      createdAt: DateTime(2026, 12, 1, 10),
    );
  }

  Future<void> reserve(Reservation r) async =>
      (await repo.prepareReservation(r, userId: 'u')).commit();

  test('مثال صاحب المحل: 1000 لرأس المال، ثم 1000 له و500 فائدة', () async {
    await reserve(draft());
    expect(stock(), 4, reason: 'خرجت عند الحجز');
    var t = totals();
    expect([t.revenue, t.cost, t.profit], [1000, 1000, 0]);

    await repo.pay(current(), 1500, deliver: true, userId: 'u');
    t = totals();
    expect([t.revenue, t.cost, t.profit], [2500, 2000, 500]);
    expect(stock(), 4, reason: 'لا تخرج مرّتين');
    expect(current().status, 'completed');
    expect(box(), 2500);

    // يوم الحجز لا فائدة فيه.
    final day1 = totals(to: DateTime(2026, 12, 1, 23, 59));
    expect(day1.profit, 0);
  });

  test('الدفع على دفعات ثم التسليم', () async {
    await reserve(draft(deposit: 500));
    expect((await repo.pay(current(), 700, userId: 'u')).remaining, 1300);
    expect(totals().profit, 0);
    await repo.pay(current(), 1000, userId: 'u');
    expect(totals().profit, 200);
    expect(current().payments.map((p) => p.amount), [500, 700, 1000]);
    await expectLater(
        repo.pay(current(), 400, userId: 'u'), throwsA(isA<Exception>()));
    expect((await repo.pay(current(), 300, userId: 'u')).remaining, 0);
    expect(current().isActive, isTrue);
    await repo.pay(current(), 0, deliver: true, userId: 'u');
    expect(current().status, 'completed');
    expect(totals().profit, 500);
    expect(box(), 2500);
  });

  test('جهازان: الدفعة تُحسب من الحالة الحالية لا من الشاشة القديمة', () async {
    await reserve(draft());
    final stale = current();
    await repo.pay(stale, 1000, userId: 'u');
    await repo.pay(stale, 200, userId: 'u');
    expect(current().paidAmount, 2200);
    expect(totals().profit, 200);
    await expectLater(repo.pay(stale, 1500, deliver: true, userId: 'u'),
        throwsA(isA<Exception>()));
  });

  test('بيع بأقلّ من سعر الشراء يظهر خسارة عند التسليم', () async {
    await reserve(draft(p: _product(buy: 3000, sell: 2500)));
    await repo.pay(current(), 1500, deliver: true, userId: 'u');
    expect(totals().profit, -500);
  });

  test('الإلغاء يعيد البضاعة: مع ردّ المال، أو العربون للمحل', () async {
    await reserve(draft());
    await repo.cancelReservation(current(), refund: true, userId: 'u');
    expect(stock(), 5);
    expect([totals().revenue, totals().profit, box()], [0, 0, 0]);
    await expectLater(
        repo.cancelReservation(current(), refund: true, userId: 'u'),
        throwsA(isA<Exception>()));
    expect(stock(), 5);

    db.docs.removeWhere((k, _) => !k.contains('products'));
    await reserve(draft());
    await repo.cancelReservation(current(), refund: false, userId: 'u');
    expect(stock(), 5);
    expect([totals().revenue, totals().profit, box()], [1000, 1000, 1000]);
  });

  test('كمية غير كافية: لا يُكتب شيء', () async {
    await expectLater(
        repo.prepareReservation(draft(qty: 6), userId: 'u'), throwsException);
    expect(stock(), 5);
    expect(db.under('stores/s/reservations'), isEmpty);
  });

  test('حجز قديم: تخرج بضاعته مرة واحدة ويُربط عربونه', () async {
    final old = draft();
    final map = old.toMap()
      ..remove('stockTaken')
      ..remove('paidAmount')
      ..remove('capitalPaid')
      ..remove('payments');
    db.docs['stores/s/reservations/r1'] = map;
    db.docs['stores/s/cashbox_transactions/t1'] = {
      'type': 'Income',
      'amount': 1000.0,
      'note': 'عربون فارسمون: أمينة',
      'timestamp': old.createdAt.toIso8601String(),
    };
    final stale = current();
    await repo.takeStock(stale);
    await repo.takeStock(stale);
    expect(stock(), 4);
    await repo.pay(stale, 1500, deliver: true, userId: 'u');
    expect(stock(), 4);
    expect(totals().profit, 500);
    expect(box(), 2500);
  });

  test('حذف دفعة من الصندوق يُنقص المدفوع', () async {
    await reserve(draft());
    final paid = await repo.pay(current(), 1200, userId: 'u');
    expect(totals().profit, 200);
    await CashboxRepository(db, storeId: 's').deleteTransaction(paid.paymentId);
    expect(current().payments, hasLength(1));
    expect(current().paidAmount, 1000);
    expect(current().capitalPaid, 1000);
    await repo.pay(current(), 1500, deliver: true, userId: 'u');
    expect(totals().profit, 500);
  });

  test('إرجاع منتج من فارسمون مُسلَّم يُلغي ماله كله', () async {
    await reserve(draft());
    await repo.pay(current(), 1500, deliver: true, userId: 'u');
    final sale = Sale(
      id: 'r1',
      items: draft().items,
      totalAmount: 2500,
      discount: 0,
      tax: 0,
      paymentMethod: 'فارسمون',
      timestamp: DateTime.now(),
      cashierId: '',
      reservationPaid: true,
    );
    await SalesRepository(db, storeId: 's').returnProductFromSale(
        sale: sale,
        returnedItem: sale.items.first,
        returnQuantity: 1,
        currentUserId: 'u');
    expect(stock(), 5);
    expect([totals().revenue, totals().profit, box()], [0, 0, 0]);
  });

  test('السلة المعلّقة تخرج من المخزون وتعود مرة واحدة', () async {
    final held = HeldCartRepository(db, storeId: 's');
    await held.hold(customerName: 'هدى', items: draft(qty: 2).items);
    expect(stock(), 3);
    final e = db.under('stores/s/held_carts').entries.single;
    final cart = HeldCart(
      id: e.key,
      customerName: 'هدى',
      items: draft(qty: 2).items,
      createdAt: DateTime(2026),
      stockTaken: e.value['stockTaken'] == true,
    );
    await held.remove(cart);
    await pumpEventQueue();
    expect(stock(), 5);
    // جهاز آخر حذفها أيضاً: لا تعود مرّتين.
    await held.remove(cart);
    await pumpEventQueue();
    expect(stock(), 5);
  });
}
