import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/services/slip.dart';
import '../../../../shared/utils/receipt_service.dart';
import '../../../../shared/widgets/barcode_scanner_dialog.dart' as c_dialog;
import '../../../inventory/domain/models/product_model.dart';
import '../../../inventory/presentation/providers/inventory_provider.dart';
import '../../../sales/data/sales_repository.dart';
import '../../../sales/domain/models/sale_model.dart';

/// بطاقة استبدال منتج داخل فاتورة.
///
/// تبحث عن البديل بالاسم أو بالباركود (كتابةً أو بالكاميرا)، وتعرض فرق
/// السعر قبل التأكيد حتى يعرف البائع كم يأخذ أو كم يُرجع للزبونة.
class ReplaceItemDialog extends ConsumerStatefulWidget {
  final Sale sale;
  final SaleItem oldItem;
  final String currentUserId;

  /// موضع السطر داخل الفاتورة — المنتج قد يتكرّر في أسطر مستقلّة.
  final int itemIndex;

  const ReplaceItemDialog({
    super.key,
    required this.sale,
    required this.oldItem,
    required this.currentUserId,
    this.itemIndex = -1,
  });

  @override
  ConsumerState<ReplaceItemDialog> createState() => _ReplaceItemDialogState();
}

class _ReplaceItemDialogState extends ConsumerState<ReplaceItemDialog> {
  final _searchController = TextEditingController();
  final _priceController = TextEditingController();

  String _query = '';
  Product? _selected;
  int _quantity = 1;
  bool _processing = false;
  bool _print = true;

  @override
  void dispose() {
    _searchController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    final barcode = await c_dialog.scanBarcodeOnce(context);
    if (barcode == null || barcode.isEmpty) return;
    _searchController.text = barcode;
    setState(() => _query = barcode);

    // باركود تام = اختيار مباشر بلا حاجة للنقر على النتيجة.
    final products = ref.read(inventoryProvider).value ?? const <Product>[];
    for (final p in products) {
      if (p.barcode == barcode) {
        _select(p);
        break;
      }
    }
  }

  void _select(Product p) {
    setState(() {
      _selected = p;
      _priceController.text = p.sellPrice.toStringAsFixed(0);
      if (_quantity > widget.oldItem.quantity) _quantity = widget.oldItem.quantity;
    });
  }

  List<Product> _matches(List<Product> products) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    return products
        .where((p) =>
            p.name.toLowerCase().contains(q) || p.barcode.toLowerCase().contains(q))
        .take(25)
        .toList();
  }

  double get _newUnitPrice =>
      double.tryParse(_priceController.text) ?? (_selected?.sellPrice ?? 0);

  double get _difference => (_newUnitPrice - widget.oldItem.unitPrice) * _quantity;

  Future<void> _confirm() async {
    final product = _selected;
    if (product == null) return;

    setState(() => _processing = true);
    try {
      await ref.read(salesRepositoryProvider).replaceProductInSale(
            sale: widget.sale,
            oldItem: widget.oldItem,
            newProduct: product,
            quantity: _quantity,
            newUnitPrice: _newUnitPrice,
            currentUserId: widget.currentUserId,
            itemIndex: widget.itemIndex,
          );
      final slip = Slip.exchange(
        sale: widget.sale,
        old: widget.oldItem,
        newProduct: product,
        quantity: _quantity,
        newUnitPrice: _newUnitPrice,
      );
      if (mounted) Navigator.pop(context, SlipChoice(slip, _print));
    } catch (e) {
      if (mounted) {
        setState(() => _processing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطأ في الاستبدال: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(inventoryProvider).value ?? const <Product>[];
    final old = widget.oldItem;
    final diff = _difference;

    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      contentPadding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      title: const Row(
        children: [
          Icon(Icons.swap_horiz, color: Color(0xFF6A5C8C)),
          SizedBox(width: 8),
          Expanded(child: Text('استبدال منتج', style: TextStyle(fontSize: 17))),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // المنتج المُستبدَل
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.07),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.arrow_back, size: 18, color: Colors.orange),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(old.product.name,
                              style: const TextStyle(fontWeight: FontWeight.bold)),
                          Text(
                            'من فاتورة ${ReceiptService.invoiceNumber(widget.sale)}'
                            ' • ${old.quantity} × ${old.unitPrice.toStringAsFixed(2)} د.ج',
                            style: const TextStyle(fontSize: 11, color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // بطاقة البحث عن البديل
              const Text('ابحث عن المنتج البديل:',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      autofocus: true,
                      style: const TextStyle(color: Color(0xFF4A3546)),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'الاسم أو الباركود...',
                        hintStyle: const TextStyle(color: Colors.grey),
                        prefixIcon:
                            const Icon(Icons.search, size: 20, color: Colors.grey),
                        border:
                            OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onChanged: (v) => setState(() {
                        _query = v;
                        _selected = null;
                      }),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    icon: const Icon(Icons.qr_code_scanner, color: Color(0xFF6A5C8C)),
                    tooltip: 'مسح باركود البديل',
                    onPressed: _scan,
                  ),
                ],
              ),

              if (_selected == null && _query.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Container(
                  constraints: const BoxConstraints(maxHeight: 190),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey.shade300),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Builder(builder: (_) {
                    final results = _matches(products);
                    if (results.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.all(14),
                        child: Text('لا يوجد منتج مطابق',
                            style: TextStyle(color: Colors.grey, fontSize: 12)),
                      );
                    }
                    return ListView.builder(
                      shrinkWrap: true,
                      itemCount: results.length,
                      itemBuilder: (context, i) {
                        final p = results[i];
                        return ListTile(
                          dense: true,
                          visualDensity: VisualDensity.compact,
                          title: Text(p.name, style: const TextStyle(fontSize: 13)),
                          subtitle: Text('${p.barcode} • متوفّر: ${p.quantity}',
                              style: const TextStyle(fontSize: 11)),
                          trailing: Text('${p.sellPrice.toStringAsFixed(0)} د.ج',
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.bold)),
                          onTap: () => _select(p),
                        );
                      },
                    );
                  }),
                ),
              ],

              if (_selected != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.07),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.arrow_forward, size: 18, color: Colors.green),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_selected!.name,
                                style: const TextStyle(fontWeight: FontWeight.bold)),
                            Text('متوفّر في المخزون: ${_selected!.quantity}',
                                style:
                                    const TextStyle(fontSize: 11, color: Colors.grey)),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        tooltip: 'اختيار غيره',
                        onPressed: () => setState(() => _selected = null),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _priceController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          isDense: true,
                          labelText: 'سعر البديل (د.ج)',
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    if (old.quantity > 1) ...[
                      const SizedBox(width: 10),
                      Column(
                        children: [
                          const Text('الكمية',
                              style: TextStyle(fontSize: 10, color: Colors.grey)),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                icon: const Icon(Icons.remove_circle_outline, size: 20),
                                onPressed: _quantity > 1
                                    ? () => setState(() => _quantity--)
                                    : null,
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                                child: Text('$_quantity',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold, fontSize: 15)),
                              ),
                              IconButton(
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                icon: const Icon(Icons.add_circle_outline, size: 20),
                                onPressed: _quantity < old.quantity
                                    ? () => setState(() => _quantity++)
                                    : null,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: (diff >= 0 ? Colors.green : Colors.red).withOpacity(0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    diff.abs() < 0.01
                        ? 'لا فرق في السعر — استبدال بالمثل.'
                        : diff > 0
                            ? 'تأخذ من الزبونة ${diff.toStringAsFixed(2)} د.ج '
                                '(البديل أغلى) — يُسجَّل دخلاً في الصندوق.'
                            : 'تُرجع للزبونة ${diff.abs().toStringAsFixed(2)} د.ج '
                                '(البديل أرخص) — يُسجَّل خروجاً من الصندوق.',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _print,
                  onChanged: _processing
                      ? null
                      : (v) => setState(() => _print = v ?? true),
                  title: const Text('طباعة وصل الاستبدال',
                      style: TextStyle(fontSize: 13)),
                  subtitle: const Text(
                      'يُطبع المنتج الجديد مع ذكر المنتج الذي حلّ محلّه',
                      style: TextStyle(fontSize: 11)),
                ),
                if (_selected!.quantity < _quantity) ...[
                  const SizedBox(height: 6),
                  const Text(
                    '⚠ الكمية المطلوبة أكبر من المتوفّر في المخزون — ستصبح الكمية سالبة.',
                    style: TextStyle(fontSize: 11, color: Colors.orange),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: _processing ? null : () => Navigator.pop(context),
            child: const Text('إلغاء')),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF6A5C8C),
            foregroundColor: Colors.white,
          ),
          onPressed: (_selected == null || _processing) ? null : _confirm,
          child: _processing
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child:
                      CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Text('تأكيد الاستبدال'),
        ),
      ],
    );
  }
}
