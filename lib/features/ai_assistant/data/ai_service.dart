import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../auth/presentation/providers/auth_provider.dart';

final aiServiceProvider = Provider<AIService>((ref) {
  final storeId = ref.watch(storeIdProvider);
  return AIService(storeId: storeId ?? '');
});

class AIService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final String storeId;

  AIService({required this.storeId});

  DocumentReference get _storeDoc => _db.collection('stores').doc(storeId);

  Future<String> gatherStoreContext() async {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    
    try {
      // 1. Inventory & Low Stock
      final productsSnap = await _storeDoc.collection('products').get();
      int totalProducts = productsSnap.docs.length;
      List<String> lowStockNames = [];
      for (var doc in productsSnap.docs) {
        final data = doc.data();
        final stock = data['stock'] ?? 0;
        if (stock < 5) {
          lowStockNames.add("${data['name']} (باقي: $stock)");
        }
      }

      // 2. Sales Today
      final salesSnap = await _storeDoc.collection('sales')
          .where('timestamp', isGreaterThanOrEqualTo: todayStart.toIso8601String())
          .get();
      
      double todaySalesTotal = 0.0;
      double todayProfitTotal = 0.0;
      
      for (var doc in salesSnap.docs) {
        final data = doc.data();
        todaySalesTotal += (data['totalAmount'] ?? 0.0).toDouble();
        todayProfitTotal += (data['profit'] ?? 0.0).toDouble();
      }

      // 3. Cashbox
      final cashboxSnap = await _storeDoc.collection('cashbox_transactions').get();
      double cashBalance = 0.0;
      for (var doc in cashboxSnap.docs) {
        final data = doc.data();
        final amount = (data['amount'] ?? 0.0).toDouble();
        if (data['type'] == 'in') {
          cashBalance += amount;
        } else {
          cashBalance -= amount;
        }
      }

      // 4. Expenses Today
      double todayExpenses = 0.0;
      for (var doc in cashboxSnap.docs) {
        final data = doc.data();
        final timestampStr = data['timestamp'] as String?;
        if (timestampStr != null && data['type'] == 'out') {
          final txDate = DateTime.tryParse(timestampStr);
          if (txDate != null && txDate.isAfter(todayStart.subtract(const Duration(seconds: 1)))) {
            todayExpenses += (data['amount'] ?? 0.0).toDouble();
          }
        }
      }

      // Build Context String
      String context = """
أنت الآن مساعد الذكاء الاصطناعي الخاص بمتجر Taha Boutique (نقطة بيع POS).
يجب أن تجيب على استفسارات المدير بناءً على هذه البيانات الحقيقية المستخرجة الآن من قاعدة البيانات:
- إجمالي المنتجات المسجلة في المخزون: $totalProducts منتج.
- المنتجات التي توشك على النفاذ (أقل من 5 قطع): ${lowStockNames.isEmpty ? 'لا يوجد' : lowStockNames.join('، ')}.
- إجمالي مبيعات اليوم: ${todaySalesTotal.toStringAsFixed(2)} د.ج.
- أرباح مبيعات اليوم: ${todayProfitTotal.toStringAsFixed(2)} د.ج.
- مصاريف ومسحوبات اليوم: ${todayExpenses.toStringAsFixed(2)} د.ج.
- الرصيد الإجمالي المتاح في صندوق النقود (لكاس): ${cashBalance.toStringAsFixed(2)} د.ج.

تعليمات هامة لك:
1. أجب باحترافية وبطريقة ذكية تعكس دورك كمدير مساعد.
2. لا تخترع أرقاماً أبداً! اعتمد فقط على البيانات أعلاه وإذا سُئلت عن شيء غير موجود أخبره أن البيانات غير متوفرة.
3. يمكنك التحدث باللغة العربية، الفرنسية، والإنجليزية بناءً على لغة المستخدم.
4. إجاباتك يجب أن تكون مباشرة ومفيدة (تجنب الإطالة).
""";

      return context;
    } catch (e) {
      return "أنت مساعد ذكي لمتجر Taha Boutique. حدث خطأ أثناء جلب بيانات المتجر ($e). أجب بشكل عام وساعد المستخدم قدر الإمكان.";
    }
  }
}
