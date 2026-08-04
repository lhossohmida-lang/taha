import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../shared/utils/receipt_service.dart';
import '../../../../shared/widgets/invoice_preview_dialog.dart';
import '../../data/customer_repository.dart';
import '../../domain/models/customer_model.dart';
import '../providers/customer_provider.dart';

const _gold = Color(0xFFC6A449);

/// صفحة الزبون: كل معاملاته المسجّلة من نقطة البيع مع إمكانية معاينة
/// وإعادة طباعة أي فاتورة.
class CustomerDetailsScreen extends ConsumerWidget {
  final Customer customer;

  const CustomerDetailsScreen({super.key, required this.customer});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // نعيد قراءة الزبون من القائمة الحيّة حتى تتحدّث الإحصائيات مباشرة.
    final live = (ref.watch(customersProvider).value ?? const <Customer>[])
        .where((c) => c.id == customer.id)
        .toList();
    final current = live.isNotEmpty ? live.first : customer;

    final salesAsync = ref.watch(customerSalesProvider(current.id));
    final dateFormat = DateFormat('yyyy-MM-dd HH:mm');

    return Scaffold(
      appBar: AppBar(
        title: Text(current.name),
        backgroundColor: Colors.white,
        elevation: 0,
        actions: [
          TextButton.icon(
            onPressed: () async {
              await ref.read(customerRepositoryProvider).setVip(current.id, !current.isVip);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(current.isVip
                        ? 'تم تحويله إلى زبون عادي'
                        : 'تم تحويله إلى زبون VIP'),
                    backgroundColor: Colors.green,
                  ),
                );
              }
            },
            icon: Icon(
              current.isVip ? Icons.person_outline : Icons.workspace_premium,
              color: current.isVip ? Colors.grey : const Color(0xFFB8860B),
            ),
            label: Text(current.isVip ? 'إلى عادي' : 'إلى VIP'),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: LinearGradient(
                colors: current.isVip
                    ? [_gold.withOpacity(0.85), const Color(0xFFB8860B)]
                    : [const Color(0xFFB59AB2), const Color(0xFFA2829F)],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      current.isVip ? Icons.workspace_premium : Icons.person,
                      color: Colors.white,
                      size: 28,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        current.name,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                      ),
                    ),
                    if (current.isVip)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.25),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text('VIP',
                            style: TextStyle(
                                color: Colors.white, fontWeight: FontWeight.bold)),
                      ),
                  ],
                ),
                if (current.phoneNumber.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(current.phoneNumber,
                      style: const TextStyle(color: Colors.white70, fontSize: 13)),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    _HeaderStat(label: 'عدد الفواتير', value: '${current.purchaseCount}'),
                    const SizedBox(width: 20),
                    _HeaderStat(
                        label: 'إجمالي المشتريات',
                        value: '${current.totalSpent.toStringAsFixed(2)} د.ج'),
                  ],
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text('سجل المعاملات',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: salesAsync.when(
              data: (sales) {
                if (sales.isEmpty) {
                  return const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.receipt_long, size: 56, color: Colors.grey),
                        SizedBox(height: 12),
                        Text('لا توجد معاملات لهذا الزبون بعد',
                            style: TextStyle(color: Colors.grey)),
                      ],
                    ),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: sales.length,
                  itemBuilder: (context, index) {
                    final sale = sales[index];
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      child: ExpansionTile(
                        leading: CircleAvatar(
                          backgroundColor: _paymentColor(sale.paymentMethod).withOpacity(0.12),
                          child: Icon(Icons.receipt,
                              color: _paymentColor(sale.paymentMethod)),
                        ),
                        title: Text(
                          'فاتورة ${ReceiptService.invoiceNumber(sale)}',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                        subtitle: Text(
                          '${dateFormat.format(sale.timestamp)} • ${sale.paymentMethod}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${sale.totalAmount.toStringAsFixed(2)} د.ج',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: _paymentColor(sale.paymentMethod),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.receipt_long, color: Color(0xFFA2829F)),
                              tooltip: 'عرض الفاتورة وإعادة طباعتها',
                              onPressed: () => showInvoicePreview(context, sale),
                            ),
                          ],
                        ),
                        children: sale.items
                            .map((item) => ListTile(
                                  dense: true,
                                  title: Text(item.product.name),
                                  subtitle: Text(
                                      '${item.unitPrice.toStringAsFixed(2)} د.ج × ${item.quantity}'),
                                  trailing: Text('${item.total.toStringAsFixed(2)} د.ج',
                                      style: const TextStyle(fontWeight: FontWeight.bold)),
                                ))
                            .toList(),
                      ),
                    );
                  },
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

  static Color _paymentColor(String method) {
    switch (method) {
      case 'نقدًا':
        return Colors.green;
      case 'كريدي':
        return Colors.orange;
      case 'فارسمون':
        return Colors.purple;
      default:
        return Colors.blue;
    }
  }
}

class _HeaderStat extends StatelessWidget {
  final String label;
  final String value;

  const _HeaderStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
        const SizedBox(height: 2),
        Text(value,
            style: const TextStyle(
                color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
      ],
    );
  }
}
