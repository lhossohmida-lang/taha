import 'models/sale_model.dart';

double _round2(double v) => (v * 100).roundToDouble() / 100;

/// ما دفعته الزبونة فعلاً مقابل [quantity] من السطر [index].
///
/// سعر السطر وحده لا يكفي: إن كان على الفاتورة تخفيض فقد دفعت أقل من سعر
/// القطعة، فيُوزَّع التخفيض على الأسطر بنسبة أسعارها. بدون ذلك يُرجَع لها
/// مال أكثر مما دفعت، وقد يصير مجموع الفاتورة سالباً.
double refundValue(Sale sale, int index, int quantity) {
  if (index < 0 || index >= sale.items.length || quantity <= 0) return 0;
  final item = sale.items[index];
  final qty = quantity > item.quantity ? item.quantity : quantity;
  // آخر ما بقي في الفاتورة: نُرجع المتبقّي كلّه فلا يبقى فتات تقريب.
  if (sale.items.length == 1 && qty == item.quantity) return sale.totalAmount;
  final subtotal = sale.subtotal;
  if (subtotal <= 0) return 0;
  return _round2(item.unitPrice * qty * sale.totalAmount / subtotal);
}

/// النقد الواجب ردّه حين تُرجَع بضاعة بيعت بالكريدي.
///
/// تُنقص قيمة البضاعة من الدين أولاً، ولا يخرج نقد إلا ما كانت قد دفعته
/// زيادةً على دينها الجديد.
double creditCashBack({
  required double totalDebt,
  required double paid,
  required double value,
}) {
  final excess = paid - (totalDebt - value);
  if (excess <= 0) return 0;
  return _round2(excess > value ? value : excess);
}
