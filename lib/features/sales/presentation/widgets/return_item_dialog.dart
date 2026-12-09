import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/services/slip.dart';
import '../../../../shared/utils/receipt_service.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/sales_repository.dart';
import '../../domain/models/sale_model.dart';
import 'refund_summary.dart';

/// نافذة إرجاع منتج من فاتورة.
///
/// تؤكّد الكمية، وتُظهر كم تردّ البائعة، وتسأل هل يُطبع وصل الإرجاع. تُغلق
/// بـ[SlipChoice] عند النجاح، وبلا شيء عند الإلغاء؛ والطباعة من مسؤولية
/// الشاشة التي فتحتها لأن هذه النافذة تزول قبلها.
class ReturnItemDialog extends ConsumerStatefulWidget {
  final Sale sale;
  final SaleItem item;

  /// موضع السطر داخل الفاتورة — المنتج قد يتكرّر في أسطر مستقلّة.
  final int index;

  const ReturnItemDialog({
    super.key,
    required this.sale,
    required this.item,
    required this.index,
  });

  @override
  ConsumerState<ReturnItemDialog> createState() => _ReturnItemDialogState();
}

class _ReturnItemDialogState extends ConsumerState<ReturnItemDialog> {
  int _quantity = 1;
  bool _processing = false;
  bool _print = true;

  Future<void> _confirm() async {
    setState(() => _processing = true);
    try {
      final userId = ref.read(currentUserProvider).value?.uid ?? 'unknown';
      final cashBack =
          await ref.read(salesRepositoryProvider).returnProductFromSale(
                sale: widget.sale,
                returnedItem: widget.item,
                returnQuantity: _quantity,
                itemIndex: widget.index,
                currentUserId: userId,
              );
      final slip = Slip.refund(
        sale: widget.sale,
        index: widget.index,
        quantity: _quantity,
        cashBack: cashBack,
      );
      if (mounted) Navigator.pop(context, SlipChoice(slip, _print));
    } catch (e) {
      if (mounted) {
        setState(() => _processing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطأ: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return AlertDialog(
      title: const Text('إرجاع منتج'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(item.product.name,
              style: const TextStyle(fontWeight: FontWeight.bold)),
          Text('من فاتورة ${ReceiptService.invoiceNumber(widget.sale)}',
              style: const TextStyle(fontSize: 12, color: Colors.grey)),
          const SizedBox(height: 14),
          if (item.quantity > 1) ...[
            const Text('الكمية المراد إرجاعها:'),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed:
                      _quantity > 1 ? () => setState(() => _quantity--) : null,
                ),
                Text('$_quantity',
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold)),
                IconButton(
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: _quantity < item.quantity
                      ? () => setState(() => _quantity++)
                      : null,
                ),
              ],
            ),
          ] else
            const Text('هل تريد إرجاع هذا المنتج؟'),
          RefundSummary(
              sale: widget.sale, index: widget.index, quantity: _quantity),
          const SizedBox(height: 4),
          CheckboxListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _print,
            onChanged:
                _processing ? null : (v) => setState(() => _print = v ?? true),
            title: const Text('طباعة وصل الإرجاع',
                style: TextStyle(fontSize: 13)),
          ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: _processing ? null : () => Navigator.pop(context),
            child: const Text('إلغاء')),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
          onPressed: _processing ? null : _confirm,
          child: _processing
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white))
              : const Text('تأكيد الإرجاع',
                  style: TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}
