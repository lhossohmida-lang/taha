import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/product_repository.dart';
import '../../domain/models/product_model.dart';

/// تعديل كمية منتج بأزرار + و − (وإدخال يدوي عند الحاجة).
Future<void> showQuantityAdjustDialog(
  BuildContext context,
  WidgetRef ref,
  Product product,
) {
  return showDialog(
    context: context,
    builder: (_) => _QuantityAdjustDialog(product: product),
  );
}

class _QuantityAdjustDialog extends ConsumerStatefulWidget {
  final Product product;

  const _QuantityAdjustDialog({required this.product});

  @override
  ConsumerState<_QuantityAdjustDialog> createState() => _QuantityAdjustDialogState();
}

class _QuantityAdjustDialogState extends ConsumerState<_QuantityAdjustDialog> {
  late int _quantity;
  late final TextEditingController _controller;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _quantity = widget.product.quantity;
    _controller = TextEditingController(text: '$_quantity');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _set(int value) {
    final v = value < 0 ? 0 : value;
    setState(() {
      _quantity = v;
      _controller.text = '$v';
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ref
          .read(productRepositoryProvider)
          .updateProduct(widget.product.copyWith(quantity: _quantity));
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('كمية «${widget.product.name}» صارت $_quantity ✓'),
          backgroundColor: Colors.green,
        ));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطأ: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final diff = _quantity - widget.product.quantity;

    return AlertDialog(
      title: Text('كمية ${widget.product.name}',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('الكمية الحالية: ${widget.product.quantity}',
                style: const TextStyle(color: Colors.grey, fontSize: 12)),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _bigButton(Icons.remove, Colors.red, () => _set(_quantity - 1)),
                const SizedBox(width: 12),
                SizedBox(
                  width: 100,
                  child: TextField(
                    controller: _controller,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 26, fontWeight: FontWeight.bold, color: Color(0xFF4A3546)),
                    decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
                    onChanged: (t) {
                      final v = int.tryParse(t);
                      if (v != null && v >= 0) setState(() => _quantity = v);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                _bigButton(Icons.add, Colors.green, () => _set(_quantity + 1)),
              ],
            ),
            const SizedBox(height: 14),
            // خطوات سريعة للكميات الكبيرة
            Wrap(
              spacing: 6,
              alignment: WrapAlignment.center,
              children: [
                for (final step in [-10, -5, 5, 10, 25])
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: const Size(0, 34),
                      foregroundColor: step < 0 ? Colors.red : Colors.green,
                    ),
                    onPressed: () => _set(_quantity + step),
                    child: Text(step > 0 ? '+$step' : '$step'),
                  ),
              ],
            ),
            if (diff != 0) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: (diff > 0 ? Colors.green : Colors.red).withOpacity(0.10),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  diff > 0 ? 'إضافة $diff قطعة' : 'إنقاص ${-diff} قطعة',
                  style: TextStyle(
                    color: diff > 0 ? Colors.green : Colors.red,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        ElevatedButton(
          onPressed: _saving || diff == 0 ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('حفظ'),
        ),
      ],
    );
  }

  Widget _bigButton(IconData icon, Color color, VoidCallback onTap) {
    return Material(
      color: color.withOpacity(0.12),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: SizedBox(width: 54, height: 54, child: Icon(icon, color: color, size: 26)),
      ),
    );
  }
}
