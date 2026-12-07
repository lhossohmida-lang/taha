import 'package:flutter/material.dart';

import '../../domain/models/sale_model.dart';
import '../../domain/refund_math.dart';

/// يقول للبائعة قبل التأكيد كم تردّ — بالرقم نفسه الذي سيُسجَّل.
class RefundSummary extends StatelessWidget {
  final Sale sale;
  final int index;
  final int quantity;

  const RefundSummary({
    super.key,
    required this.sale,
    required this.index,
    required this.quantity,
  });

  @override
  Widget build(BuildContext context) {
    final value = refundValue(sale, index, quantity).toStringAsFixed(2);
    final isCredit = sale.paymentMethod == 'كريدي';

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        isCredit
            ? 'يُنقص من دينها $value د.ج.\n'
                'لا تُعطى نقداً إلا ما دفعته زيادةً على دينها الجديد.'
            : 'أعطِ الزبونة $value د.ج',
        textAlign: TextAlign.center,
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
      ),
    );
  }
}
