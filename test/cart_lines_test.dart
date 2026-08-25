import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/inventory/domain/models/product_model.dart';
import 'package:taha_boutique/features/sales/presentation/providers/cart_provider.dart';

/// كل قطعة سطر مستقلّ في السلة، حتى لو تكرّر المنتج — ليعدّل البائع سعر
/// قطعة دون أختها، ولترى الزبونة عدد القطع الحقيقي.
void main() {
  Product p(String id, double price) => Product(
        id: id,
        name: 'منتج $id',
        barcode: '6130$id',
        purchasePrice: price / 2,
        sellPrice: price,
        quantity: 10,
        minQuantity: 1,
      );

  late ProviderContainer c;
  setUp(() => c = ProviderContainer());
  tearDown(() => c.dispose());

  test('نفس المنتج مرّتين = سطران لا سطر واحد', () {
    final notifier = c.read(cartProvider.notifier);
    final a = p('a', 1000);
    notifier.addProduct(a);
    notifier.addProduct(a);

    final cart = c.read(cartProvider);
    expect(cart.length, 2);
    expect(cart[0].quantity, 1);
    expect(cart[1].quantity, 1);
    expect(notifier.totalAmount, 2000);
  });

  test('تعديل سعر سطر لا يمسّ السطر الآخر لنفس المنتج', () {
    final notifier = c.read(cartProvider.notifier);
    final a = p('a', 1000);
    notifier.addProduct(a);
    notifier.addProduct(a);

    notifier.updatePriceAt(0, 700);

    final cart = c.read(cartProvider);
    expect(cart[0].unitPrice, 700);
    expect(cart[1].unitPrice, 1000);
    expect(notifier.totalAmount, 1700);
  });

  test('حذف سطر يترك بقية الأسطر كما هي', () {
    final notifier = c.read(cartProvider.notifier);
    notifier.addProduct(p('a', 1000));
    notifier.addProduct(p('b', 500));
    notifier.addProduct(p('a', 1000));

    notifier.removeAt(1);

    final cart = c.read(cartProvider);
    expect(cart.length, 2);
    expect(cart.every((i) => i.product.id == 'a'), isTrue);
    expect(notifier.totalAmount, 2000);
  });

  test('الكمية صفر تحذف السطر', () {
    final notifier = c.read(cartProvider.notifier);
    notifier.addProduct(p('a', 1000));
    notifier.updateQuantityAt(0, 0);
    expect(c.read(cartProvider), isEmpty);
  });

  test('زيادة كمية سطر تعمل على موضعه', () {
    final notifier = c.read(cartProvider.notifier);
    final a = p('a', 1000);
    notifier.addProduct(a);
    notifier.addProduct(a);
    notifier.updateQuantityAt(1, 3);

    final cart = c.read(cartProvider);
    expect(cart[0].quantity, 1);
    expect(cart[1].quantity, 3);
    expect(notifier.totalAmount, 4000);
  });
}
