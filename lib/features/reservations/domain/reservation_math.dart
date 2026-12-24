import 'dart:math';

import '../../sales/domain/models/sale_model.dart';

/// تكلفة شراء بضاعة الحجز.
double reservationCost(List<SaleItem> items) => items.fold<double>(
    0, (a, i) => a + i.product.purchasePrice * i.quantity);

/// كم من الدفعة يذهب إلى رأس المال.
///
/// المال يغطّي سعر الشراء أولاً، وما زاد عنه فائدة. مثال: شراء 2000 وبيع
/// 2500: دفعة 1000 كلّها رأس مال، ثم 1500 منها 1000 رأس مال و500 فائدة.
double capitalPart({
  required double cost,
  required double capitalPaid,
  required double amount,
}) =>
    max(0, min(amount, cost - capitalPaid));

/// حصّة رأس المال من دفعة. [last] = سُلّمت البضاعة معها: إن بيعت بأقلّ من
/// سعر شرائها يُضاف ما لم يُغطَّ، فيظهر خسارة بدل أن يضيع.
double paymentSplit({
  required double cost,
  required double capitalPaid,
  required double amount,
  required bool last,
}) {
  if (last) return max(0, cost - capitalPaid);
  return capitalPart(cost: cost, capitalPaid: capitalPaid, amount: amount);
}
