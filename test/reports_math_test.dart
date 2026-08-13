import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/cashbox/presentation/providers/cashbox_provider.dart';
import 'package:taha_boutique/features/reports/presentation/providers/reports_provider.dart';

void main() {
  group('تصنيف سحب الأرباح', () {
    test('النوع الجديد يُصنَّف سحب أرباح', () {
      expect(isProfitWithdrawal(kProfitWithdrawalType, null), isTrue);
    });

    test('الحركات القديمة تُعرف بملاحظتها', () {
      expect(isProfitWithdrawal('Withdrawal', 'إغلاق الصندوق — سحب الأرباح'), isTrue);
      expect(isProfitWithdrawal('Withdrawal', 'سحب أرباح / إغلاق الصندوق'), isTrue);
    });

    test('المصاريف العادية ليست سحب أرباح', () {
      expect(isProfitWithdrawal('Expense', 'كهرباء'), isFalse);
      expect(isProfitWithdrawal('Withdrawal', 'سلفة للعامل'), isFalse);
      expect(isProfitWithdrawal('Withdrawal', ''), isFalse);
    });
  });

  group('وعاء الزكاة', () {
    test('يجمع المخزون العادي والخاص والصندوق والكريديات', () {
      final container = ProviderContainer(overrides: [
        inventoryRetailValueProvider.overrideWithValue(100000), // مخزون عادي
        specialStockRetailValueProvider.overrideWithValue(40000), // مخزون خاص
        cashboxBalanceProvider.overrideWithValue(25000), // نقود
        receivablesProvider.overrideWithValue(15000), // كريديات
      ]);
      addTearDown(container.dispose);

      expect(container.read(zakatBaseProvider), 180000);
      expect(container.read(zakatProvider), closeTo(4500, 0.001)); // 2.5٪
    });

    test('المخزون الخاص لا يسقط من الوعاء', () {
      final withSpecial = ProviderContainer(overrides: [
        inventoryRetailValueProvider.overrideWithValue(100000),
        specialStockRetailValueProvider.overrideWithValue(40000),
        cashboxBalanceProvider.overrideWithValue(0),
        receivablesProvider.overrideWithValue(0),
      ]);
      addTearDown(withSpecial.dispose);

      // 140000 لا 100000 — لو سقط الخاص لكانت 2500 بدل 3500
      expect(withSpecial.read(zakatProvider), closeTo(3500, 0.001));
    });

    test('كريديات الزبائن داخلة في الوعاء', () {
      final c = ProviderContainer(overrides: [
        inventoryRetailValueProvider.overrideWithValue(0),
        specialStockRetailValueProvider.overrideWithValue(0),
        cashboxBalanceProvider.overrideWithValue(0),
        receivablesProvider.overrideWithValue(80000),
      ]);
      addTearDown(c.dispose);
      expect(c.read(zakatProvider), closeTo(2000, 0.001));
    });
  });
}
