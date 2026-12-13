import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/orders/domain/models/order_model.dart';

StoreOrder order({
  String type = 'purchase',
  bool deducted = true,
  bool restored = false,
  List<OrderItem>? items,
}) =>
    StoreOrder(
      id: 'o1',
      orderNumber: 'TB-2026-0001',
      type: type,
      customer: const OrderCustomer(fullName: 'س', phone: '0551234567', wilaya: 'باتنة'),
      items: items ??
          const [
            OrderItem(productId: 'new1', name: 'معطف', price: 8000, qty: 2, size: '38', color: 'أسود'),
            OrderItem(productId: 'new1', name: 'معطف', price: 8000, qty: 1, size: '40', color: 'أسود'),
            OrderItem(productId: 'new1', name: 'معطف', price: 8000, qty: 1, size: '42', color: 'رمادي'),
          ],
      subtotal: 32000,
      total: 32000,
      deposit: const OrderDeposit(required: 0),
      status: 'pending',
      stockDeducted: deducted,
      stockRestored: restored,
    );

void main() {
  test('معرّف وثيقة المخزون يطابق ما يكتبه الموقع حرفاً بحرف', () {
    // القيم نفسها التي تنتجها encodeURIComponent في store-web.
    expect(webStockId('new1', 'أسود'), 'new1__%D8%A3%D8%B3%D9%88%D8%AF');
    expect(webStockId('new1', 'رمادي'), 'new1__%D8%B1%D9%85%D8%A7%D8%AF%D9%8A');
    expect(webStockId('new1', ''), 'new1___');
    expect(webStockId('new1', 'فار ميليتار'), 'new1__%D9%81%D8%A7%D8%B1%20%D9%85%D9%8A%D9%84%D9%8A%D8%AA%D8%A7%D8%B1');
  });

  test('معرّف المقاس يطابق الموقع', () {
    expect(webStockId('new1', 'أسود', '38'), 'new1__%D8%A3%D8%B3%D9%88%D8%AF__38');
  });

  test('الإرجاع لوثيقة المقاس إن وُجدت، وإلا لوثيقة اللون', () {
    final have = {webStockId('new1', 'أسود', '38'), webStockId('new1', 'أسود'), webStockId('new1', 'رمادي')};
    final back = order().webStockReturns(have.contains);
    expect(back[webStockId('new1', 'أسود', '38')], 2);
    expect(back[webStockId('new1', 'أسود')], 1); // مقاس 40 بلا وثيقة خاصة
    expect(back[webStockId('new1', 'رمادي')], 1);
    expect(back.length, 3);
    expect(order().webStockCandidates.length, 5);
  });

  test('لا إرجاع لاستفسار، ولما لم يُنقص، ولما أُرجع من قبل', () {
    for (final o in [order(type: 'inquiry'), order(deducted: false), order(restored: true)]) {
      expect(o.restoresWebStock, isFalse);
      expect(o.webStockCandidates, isEmpty);
      expect(o.webStockReturns((_) => true), isEmpty);
    }
  });
}
