import '../../sales/domain/models/sale_model.dart';

/// نوع الحركة المخصّص لإرجاع منتج إلى الزبونة.
///
/// إرجاع المنتج **ليس مصروفاً على المحل**، بل إلغاء لجزء من بيعة: الفاتورة
/// نفسها تُنقص فتقلّ المبيعات والفائدة تلقائياً، والنقود تخرج من الصندوق.
/// حسابه ضمن المصاريف كان يُنقص «الفائدة بعد المصاريف» مرّتين — مرّة لأن
/// الفاتورة نقصت ومرّة لأنه عُدّ مصروفاً.
const String kRefundType = 'Refund';

/// مجاميع فترة: المداخيل وتكلفة البضاعة المقابلة لها.
class ReportTotals {
  final double revenue;
  final double cost;

  const ReportTotals(this.revenue, this.cost);

  double get profit => revenue - cost;
}

double saleCost(Sale sale) => sale.items
    .fold<double>(0, (a, i) => a + i.product.purchasePrice * i.quantity);

/// هل هذه الحركة مال قُبض من دين كريدي (دفعة أولى أو لاحقة)؟
///
/// الحركات القديمة لا تحمل `creditAccountId` فنعرفها بملاحظتها.
bool isCreditCollection(Map<String, dynamic> tx) {
  if (tx['type'] != 'Income') return false;
  if ((tx['creditAccountId'] as String? ?? '').isNotEmpty) return true;
  final note = tx['note'] as String? ?? '';
  return note.startsWith('دفعة أولى لكريدي') ||
      note.startsWith('دفعة من حساب كريدي');
}

/// هل هذه الحركة دفعة فارسمون (العربون أو دفعة بعده)؟
bool isReservationPayment(Map<String, dynamic> tx) =>
    tx['type'] == 'Income' &&
    (tx['reservationId'] as String? ?? '').isNotEmpty;

/// مداخيل وتكلفة الفترة.
///
/// القاعدة: **المال يُحسب حين يُقبض أو يُردّ**.
///
/// * البيع النقدي: يُحسب مجموع الفاتورة في يومها.
/// * الفارسمون: تُحسب كل دفعة يوم دفعها، وتذهب إلى رأس المال أولاً حتى
///   يُغطّى سعر الشراء (`costPart`) ثم تصير فائدة. الحجوزات القديمة التي
///   اكتملت قبل هذا النظام تُحسب فاتورتها في يومها.
/// * الكريدي: الفاتورة لا تُحسب إطلاقاً، وتُحسب كل دفعة يوم دفعها، وتكلفتها
///   بنسبة تكلفة بضاعة ذلك الحساب.
/// * الإرجاع والاستبدال: يُحسبان يوم حدوثهما. الفاتورة الأصلية عُدّلت في
///   قاعدة البيانات، فنُعيد لها قيمتها في يومها (`saleAt`) ثم نطبّق الفرق
///   في يوم العملية. إن كان اليومان واحداً تلاشى أحدهما بالآخر.
ReportTotals computeTotals({
  required List<Sale> sales,
  required List<Map<String, dynamic>> cash,
  required DateTime start,
  required DateTime end,
}) {
  bool inRange(DateTime? d) =>
      d != null && !d.isBefore(start) && !d.isAfter(end);

  var revenue = 0.0;
  var cost = 0.0;
  var creditTotal = 0.0;
  var creditCost = 0.0;
  final accounts = <String, List<double>>{}; // [المجموع، التكلفة]

  for (final sale in sales) {
    if (sale.paymentMethod == 'كريدي') {
      final c = saleCost(sale);
      creditTotal += sale.totalAmount;
      creditCost += c;
      final id = sale.creditAccountId;
      if (id != null) {
        final entry = accounts.putIfAbsent(id, () => [0, 0]);
        entry[0] += sale.totalAmount;
        entry[1] += c;
      }
    } else if (!sale.reservationPaid && inRange(sale.timestamp)) {
      revenue += sale.totalAmount;
      cost += saleCost(sale);
    }
  }

  double ratio(Map<String, dynamic> tx) {
    final stored = tx['costRatio'];
    if (stored is num) return stored.toDouble();
    final entry = accounts[tx['creditAccountId']];
    if (entry != null && entry[0] > 0) return entry[1] / entry[0];
    return creditTotal > 0 ? creditCost / creditTotal : 0;
  }

  DateTime? date(Object? raw) => raw is String ? DateTime.tryParse(raw) : null;

  for (final tx in cash) {
    final at = date(tx['timestamp']);
    final amount = (tx['amount'] as num? ?? 0).toDouble();

    if (tx['adjRevenue'] is num) {
      final dr = (tx['adjRevenue'] as num).toDouble();
      final dc = (tx['adjCost'] as num? ?? 0).toDouble();
      if (inRange(date(tx['saleAt']))) {
        revenue -= dr;
        cost -= dc;
      }
      if (inRange(at)) {
        revenue += dr;
        cost += dc;
      }
    } else if (inRange(at)) {
      if (isReservationPayment(tx)) {
        revenue += amount;
        cost += (tx['costPart'] as num? ?? 0).toDouble();
      } else if (isCreditCollection(tx)) {
        revenue += amount;
        cost += amount * ratio(tx);
      } else if (tx['creditRefund'] == true) {
        revenue -= amount;
        cost -= amount * ratio(tx);
      }
    }
  }

  return ReportTotals(revenue, cost);
}
