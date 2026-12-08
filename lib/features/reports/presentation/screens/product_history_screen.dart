import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../shared/utils/receipt_service.dart';
import '../../../../shared/widgets/barcode_scanner_dialog.dart' as c_dialog;
import '../../../../shared/widgets/invoice_preview_dialog.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../inventory/domain/models/product_model.dart';
import '../../../inventory/presentation/providers/inventory_provider.dart';
import '../../../sales/data/sales_repository.dart';
import '../../../sales/domain/models/sale_model.dart';
import '../providers/reports_provider.dart';
import '../widgets/replace_item_dialog.dart';
import '../../../../shared/services/device_mode.dart';
import '../../../../shared/services/receipt_lookup.dart';
import '../../../../shared/services/receipt_open.dart';
import '../../../../shared/utils/receipt_code.dart';
import '../../../sales/presentation/widgets/refund_summary.dart';

/// سطر نتيجة: فاتورة تحوي المنتج المطلوب + العنصر المطابق داخلها.
class _Hit {
  final Sale sale;
  final SaleItem item;
  const _Hit(this.sale, this.item);
}

/// البحث عن منتج بيع سابقاً — بالباركود (كتابة أو كاميرا) أو بالاسم.
///
/// يبحث في **كل** السجل بلا نظر إلى فترة التقارير المختارة.
class ProductHistoryScreen extends ConsumerStatefulWidget {
  const ProductHistoryScreen({super.key, this.saleId});

  /// فاتورة واحدة مُسح وصلها: منتجاتها مع أزرار الإرجاع والاستبدال.
  final String? saleId;

  @override
  ConsumerState<ProductHistoryScreen> createState() => _ProductHistoryScreenState();
}

class _ProductHistoryScreenState extends ConsumerState<ProductHistoryScreen> {
  final _controller = TextEditingController();
  String _query = '';

  static final _dateFormat = DateFormat('yyyy-MM-dd HH:mm');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// يطابق عنصر الفاتورة مع نص البحث (باركود تام أو جزء من الاسم).
  bool _matches(SaleItem item, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return false;
    final barcode = item.product.barcode.toLowerCase();
    final name = item.product.name.toLowerCase();
    return barcode == q || barcode.contains(q) || name.contains(q);
  }

  Future<void> _scanBarcode() async {
    final barcode = await c_dialog.scanBarcodeOnce(context);
    final receipt = barcode == null ? null : ReceiptCode.decode(barcode);
    if (receipt != null) {
      if (mounted) await openReceipt(ref, receipt);
    } else if (barcode != null && barcode.isNotEmpty) {
      _controller.text = barcode;
      setState(() => _query = barcode);
    }
  }

  Widget _invoice(String saleId) {
    final async = ref.watch(saleByIdProvider(saleId));
    return Scaffold(
      appBar: AppBar(
        title: const Text('الوصل الممسوح'),
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: async.when(
        data: (sale) => sale == null || sale.items.isEmpty
            ? const Center(
                child: Text('لم تعد هذه الفاتورة موجودة (حُذفت أو أُرجعت)',
                    style: TextStyle(color: Colors.grey)))
            : ListView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: [
                  _buildHit(_Hit(sale, sale.items.first), invoice: true),
                ],
              ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('خطأ: $e')),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scanned = widget.saleId;
    if (scanned != null) return _invoice(scanned);

    // salesReportsProvider غير مفلتر بالتاريخ — هذا ما نريده هنا.
    final salesAsync = ref.watch(salesReportsProvider);
    final products = ref.watch(inventoryProvider).value ?? const <Product>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text('بحث عن منتج في السجل'),
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    style: const TextStyle(color: Color(0xFF4A3546)),
                    decoration: InputDecoration(
                      hintText: 'اكتب الباركود أو اسم المنتج...',
                      hintStyle: const TextStyle(color: Colors.grey),
                      prefixIcon: const Icon(Icons.search, color: Colors.grey),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.clear, color: Colors.grey),
                              onPressed: () {
                                _controller.clear();
                                setState(() => _query = '');
                              },
                            ),
                      filled: true,
                      fillColor: Colors.white.withOpacity(0.9),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 52,
                  width: 52,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      padding: EdgeInsets.zero,
                      backgroundColor: const Color(0xFFA2829F),
                    ),
                    onPressed: _scanBarcode,
                    child: const Icon(Icons.qr_code_scanner, color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                'البحث يشمل كل الفواتير في كل الأوقات — لا يتأثّر بالفترة المختارة في التقارير.',
                style: TextStyle(fontSize: 11, color: Colors.grey),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: salesAsync.when(
              data: (sales) {
                if (_query.trim().isEmpty) {
                  // اقتراحات: منتجات المخزون لتسهيل الاختيار
                  return _buildSuggestions(products);
                }

                final hits = <_Hit>[];
                for (final sale in sales) {
                  for (final item in sale.items) {
                    if (_matches(item, _query)) hits.add(_Hit(sale, item));
                  }
                }

                if (hits.isEmpty) {
                  return const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.search_off, size: 56, color: Colors.grey),
                        SizedBox(height: 12),
                        Text('لم يُبَع هذا المنتج في أي فاتورة',
                            style: TextStyle(color: Colors.grey)),
                      ],
                    ),
                  );
                }

                final totalQty = hits.fold<int>(0, (s, h) => s + h.item.quantity);
                final totalValue = hits.fold<double>(0.0, (s, h) => s + h.item.total);
                final totalProfit = hits.fold<double>(
                    0.0,
                    (s, h) =>
                        s +
                        ((h.item.unitPrice - h.item.product.purchasePrice) * h.item.quantity));

                return Column(
                  children: [
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFA2829F).withOpacity(0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFA2829F).withOpacity(0.25)),
                      ),
                      child: Row(
                        children: [
                          _Summary(label: 'عدد الفواتير', value: '${hits.length}'),
                          _Summary(label: 'الكمية المباعة', value: '$totalQty'),
                          _Summary(
                              label: 'إجمالي المبيع',
                              value: totalValue.toStringAsFixed(0)),
                          // الكاشير لا يرى الفائدة.
                          if (!ref.watch(deviceModeProvider).isCashier)
                          _Summary(
                              label: 'الفائدة',
                              value: totalProfit.toStringAsFixed(0),
                              color: Colors.green),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ListView.builder(
                        padding: const EdgeInsets.only(bottom: 24),
                        itemCount: hits.length,
                        itemBuilder: (context, index) => _buildHit(hits[index]),
                      ),
                    ),
                  ],
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('خطأ: $e')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSuggestions(List<Product> products) {
    if (products.isEmpty) {
      return const Center(
        child: Text('امسح باركود المنتج أو اكتب اسمه', style: TextStyle(color: Colors.grey)),
      );
    }
    return ListView(
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(14, 8, 14, 6),
          child: Text('أو اختر من المخزون:',
              style: TextStyle(fontSize: 12, color: Colors.grey)),
        ),
        ...products.take(30).map((p) => ListTile(
              dense: true,
              leading: const Icon(Icons.inventory_2_outlined, size: 20, color: Colors.grey),
              title: Text(p.name, style: const TextStyle(fontSize: 13)),
              subtitle: Text(p.barcode, style: const TextStyle(fontSize: 11)),
              onTap: () {
                final key = p.barcode.isNotEmpty ? p.barcode : p.name;
                _controller.text = key;
                setState(() => _query = key);
              },
            )),
      ],
    );
  }

  Widget _detail(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 1.5),
        child: Row(
          children: [
            SizedBox(
              width: 96,
              child: Text('$label:',
                  style: const TextStyle(fontSize: 11, color: Colors.grey)),
            ),
            Expanded(
              child: Text(value,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      );

  Widget _buildHit(_Hit hit, {bool invoice = false}) {
    final sale = hit.sale;
    final item = hit.item;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ExpansionTile(
        initiallyExpanded: invoice,
        // العنوان أسماء المنتجات لا رقم الفاتورة — الرقم يظهر عند الفتح.
        leading: CircleAvatar(
          backgroundColor: const Color(0xFFA2829F).withOpacity(0.12),
          child: const Icon(Icons.receipt, color: Color(0xFFA2829F), size: 20),
        ),
        title: Text(
          sale.items.map((e) => e.product.name).join('  +  '),
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          invoice
              ? 'الإجمالي ${sale.totalAmount.toStringAsFixed(2)} د.ج'
              : 'الكمية ${item.quantity} × ${item.unitPrice.toStringAsFixed(2)} د.ج'
                  ' = ${item.total.toStringAsFixed(2)} د.ج',
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(height: 1),
          const SizedBox(height: 8),
          _detail('رقم الفاتورة', ReceiptService.invoiceNumber(sale)),
          _detail('وقت البيع', _dateFormat.format(sale.timestamp)),
          _detail('طريقة الدفع', sale.paymentMethod),
          if ((sale.customerName ?? '').isNotEmpty)
            _detail('الزبون',
                sale.customerName! + (sale.customerIsVip ? '  (VIP)' : '')),
          _detail('إجمالي الفاتورة', '${sale.totalAmount.toStringAsFixed(2)} د.ج'),
          if (sale.discount > 0)
            _detail('التخفيض', '${sale.discount.toStringAsFixed(2)} د.ج'),
          const SizedBox(height: 8),
          const Text('كل منتجات هذه الفاتورة:',
              style: TextStyle(fontSize: 11, color: Colors.grey)),
          const SizedBox(height: 4),
          ...sale.items.map((it) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 1),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(it.product.name,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: !invoice && it.product.id == item.product.id
                                ? FontWeight.bold
                                : FontWeight.normal,
                          )),
                    ),
                    Text('${it.quantity} × ${it.unitPrice.toStringAsFixed(2)}',
                        style: const TextStyle(fontSize: 11)),
                    const SizedBox(width: 8),
                    Text('${it.total.toStringAsFixed(2)} د.ج',
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.bold)),
                  ],
                ),
              )),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => showInvoicePreview(context, sale),
                  icon: const Icon(Icons.image_outlined, size: 16),
                  label: const Text('عرض الفاتورة', style: TextStyle(fontSize: 12)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.orange),
                  onPressed: () => _pickItemThen(sale, item, _showReturnDialog),
                  icon: const Icon(Icons.undo, size: 16),
                  label: const Text('إرجاع المنتج', style: TextStyle(fontSize: 12)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF6A5C8C)),
                  onPressed: () => _pickItemThen(sale, item, _showReplaceDialog),
                  icon: const Icon(Icons.swap_horiz, size: 16),
                  label: const Text('استبدال', style: TextStyle(fontSize: 12)),
                ),
              ),
              // ولا يحذف الفواتير.
              if (!ref.watch(deviceModeProvider).isCashier) ...[
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                  onPressed: () => _deleteSale(sale),
                  icon: const Icon(Icons.delete_outline, size: 16),
                  label: const Text('حذف الفاتورة', style: TextStyle(fontSize: 12)),
                ),
              ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  /// يسأل عن أي منتج من الفاتورة قبل الإرجاع أو الاستبدال.
  ///
  /// الفاتورة قد تحوي عدّة منتجات، وكانت العملية تقع دائماً على المنتج
  /// الذي طابق البحث فقط، فلا يمكن إرجاع غيره من نفس الفاتورة.
  Future<void> _pickItemThen(
    Sale sale,
    SaleItem matched,
    Future<void> Function(Sale sale, SaleItem item, int index) action,
  ) async {
    if (sale.items.length <= 1) {
      await action(sale, sale.items.first, 0);
      return;
    }

    final matchedIndex = sale.items.indexOf(matched);
    final chosen = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('أي منتج من الفاتورة؟', style: TextStyle(fontSize: 17)),
        children: [
          for (int i = 0; i < sale.items.length; i++)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, i),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                decoration: i == matchedIndex
                    ? BoxDecoration(
                        color: const Color(0xFFA2829F).withOpacity(0.10),
                        borderRadius: BorderRadius.circular(8),
                      )
                    : null,
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(sale.items[i].product.name,
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 14)),
                          Text(
                            '${sale.items[i].quantity} × '
                            '${sale.items[i].unitPrice.toStringAsFixed(2)} د.ج',
                            style: const TextStyle(fontSize: 11, color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                    Text('${sale.items[i].total.toStringAsFixed(2)} د.ج',
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
          ),
        ],
      ),
    );

    if (chosen == null || !mounted) return;
    await action(sale, sale.items[chosen], chosen);
  }

  /// بطاقة الاستبدال: تبحث عن البديل بالاسم أو بالباركود ثم تنفّذ التبديل.
  Future<void> _showReplaceDialog(Sale sale, SaleItem item, int index) async {
    final userId = ref.read(currentUserProvider).value?.uid ?? '';
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => ReplaceItemDialog(
        sale: sale,
        oldItem: item,
        itemIndex: index,
        currentUserId: userId,
      ),
    );
    if (done == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('تم استبدال المنتج داخل الفاتورة ✓'),
        backgroundColor: Colors.green,
      ));
    }
  }

  Future<void> _deleteSale(Sale sale) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الفاتورة', style: TextStyle(color: Colors.red)),
        content: const Text(
            'سيتم إرجاع كل منتجاتها إلى المخزون، وحذف حركتها من صندوق النقود، '
            'وحذفها من سجل التقارير.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف نهائي', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      await ref.read(salesRepositoryProvider).deleteSaleEverywhere(sale);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('تم حذف الفاتورة وإرجاع المنتجات ✓'),
          backgroundColor: Colors.green,
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطأ: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _showReturnDialog(Sale sale, SaleItem item, int index) async {
    int quantity = 1;
    bool processing = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('إرجاع منتج'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(item.product.name, style: const TextStyle(fontWeight: FontWeight.bold)),
              Text('من فاتورة ${ReceiptService.invoiceNumber(sale)}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey)),
              const SizedBox(height: 14),
              if (item.quantity > 1) ...[
                const Text('الكمية المراد إرجاعها:'),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: quantity > 1 ? () => setDlg(() => quantity--) : null,
                    ),
                    Text('$quantity',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline),
                      onPressed:
                          quantity < item.quantity ? () => setDlg(() => quantity++) : null,
                    ),
                  ],
                ),
              ] else
                const Text('هل تريد إرجاع هذا المنتج؟'),
              RefundSummary(sale: sale, index: index, quantity: quantity),
            ],
          ),
          actions: [
            TextButton(
                onPressed: processing ? null : () => Navigator.pop(ctx),
                child: const Text('إلغاء')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              onPressed: processing
                  ? null
                  : () async {
                      setDlg(() => processing = true);
                      try {
                        final userId = ref.read(currentUserProvider).value?.uid ?? 'unknown';
                        await ref.read(salesRepositoryProvider).returnProductFromSale(
                              sale: sale,
                              returnedItem: item,
                              returnQuantity: quantity,
                              itemIndex: index,
                              currentUserId: userId,
                            );
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                            content: Text('تم الإرجاع بنجاح ✓'),
                            backgroundColor: Colors.green,
                          ));
                        }
                      } catch (e) {
                        if (ctx.mounted) {
                          setDlg(() => processing = false);
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(content: Text('خطأ: $e'), backgroundColor: Colors.red),
                          );
                        }
                      }
                    },
              child: processing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('تأكيد الإرجاع', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;

  const _Summary({required this.label, required this.value, this.color});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: color ?? const Color(0xFFA2829F),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
