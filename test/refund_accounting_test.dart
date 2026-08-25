import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/reports/presentation/providers/reports_provider.dart';

/// إرجاع منتج ليس مصروفاً على المحل: الفاتورة نفسها تنقص فتقلّ المبيعات
/// والفائدة تلقائياً. عدّه مصروفاً كان يُنقص الأرباح مرّتين.
void main() {
  group('تصنيف الإرجاع', () {
    test('النوع الجديد يُصنَّف إرجاعاً', () {
      expect(isRefund(kRefundType, null), isTrue);
    });

    test('حركات الإرجاع القديمة تُعرف بملاحظتها', () {
      expect(isRefund('Expense', 'إرجاع منتج من فاتورة A1B2C3D4'), isTrue);
      expect(isRefund('Expense', 'فرق استبدال (حجاب ← روب) — فاتورة A1B2'), isTrue);
    });

    test('المصاريف الحقيقية ليست إرجاعاً', () {
      expect(isRefund('Expense', 'كهرباء'), isFalse);
      expect(isRefund('Expense', 'كراء المحل'), isFalse);
      expect(isRefund('Withdrawal', 'سلفة للعامل'), isFalse);
      expect(isRefund('Expense', ''), isFalse);
    });

    test('الإرجاع وسحب الأرباح صنفان مختلفان', () {
      expect(isProfitWithdrawal(kRefundType, 'إرجاع منتج'), isFalse);
      expect(isRefund(kProfitWithdrawalType, 'إغلاق الصندوق'), isFalse);
    });
  });

  group('ما يدخل في المصاريف', () {
    /// نفس الشرط المستعمل في filteredExpensesProvider.
    bool countsAsExpense(String type, String note) {
      if (type == 'Income' || type == 'Initial') return false;
      if (isProfitWithdrawal(type, note)) return false;
      if (isRefund(type, note)) return false;
      return true;
    }

    test('المصروف العادي يُحسب', () {
      expect(countsAsExpense('Expense', 'كهرباء'), isTrue);
      expect(countsAsExpense('Withdrawal', 'سلفة للعامل'), isTrue);
    });

    test('الدخل والرصيد الافتتاحي لا يُحسبان', () {
      expect(countsAsExpense('Income', 'مبيعات فاتورة X'), isFalse);
      expect(countsAsExpense('Initial', ''), isFalse);
    });

    test('الإرجاع وسحب الأرباح لا يُحسبان مصروفاً', () {
      expect(countsAsExpense(kRefundType, 'إرجاع منتج'), isFalse);
      expect(countsAsExpense(kProfitWithdrawalType, 'إغلاق الصندوق'), isFalse);
      // وحتى الحركات القديمة المسجَّلة خطأً كـ Expense
      expect(countsAsExpense('Expense', 'إرجاع منتج من فاتورة A1'), isFalse);
      expect(countsAsExpense('Withdrawal', 'سحب أرباح / إغلاق الصندوق'), isFalse);
    });
  });
}
