import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/orders/domain/web_prices.dart';

void main() {
  test('أسعار التصاميم وقطعها بمعرّفات بنود الطلبية', () {
    final prices = webPrices({
      'a': {
        'price': 5200,
        'pieces': [
          {'name': 'حقيبة', 'price': 1500},
          {'name': '', 'price': 1},
          {'name': 'خمار', 'price': 900.5},
        ],
      },
      'b': {'price': 0},
    });

    expect(prices, {'a': 5200.0, 'a~p0': 1500.0, 'a~p1': 900.5});
  });
}
