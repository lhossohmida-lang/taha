import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../shared/widgets/invoice_preview_dialog.dart';
import '../../../auth/domain/models/user_model.dart';
import '../../../reports/presentation/providers/reports_provider.dart';
import '../../../sales/domain/models/sale_model.dart';

/// كل ما باعه العامل — الفواتير بأسماء منتجاتها ووقتها لا برقم الفاتورة.
///
/// صاحب المحل يريد أن يعرف *ماذا* باع العامل ومتى، ورقم الفاتورة لا يقول
/// شيئاً عن ذلك، لذلك العنوان هنا أسماء المنتجات والسطر تحته الوقت.
class EmployeeSalesTab extends ConsumerWidget {
  final UserModel employee;

  const EmployeeSalesTab({super.key, required this.employee});

  static final _dayFormat = DateFormat('EEEE d MMMM yyyy', 'ar');
  static final _timeFormat = DateFormat('HH:mm');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final salesAsync = ref.watch(salesReportsProvider);
    final sales = ref.watch(employeeSalesProvider(employee.uid));

    if (salesAsync.isLoading && sales.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (salesAsync.hasError && sales.isEmpty) {
      return Center(child: Text('خطأ: ${salesAsync.error}'));
    }
    if (sales.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.receipt_long_outlined, size: 56, color: Colors.grey),
              SizedBox(height: 12),
              Text('لم يسجّل هذا العامل أي بيع بعد',
                  style: TextStyle(color: Colors.grey)),
            ],
          ),
        ),
      );
    }

    final totalValue = sales.fold<double>(0, (s, x) => s + x.totalAmount);
    final totalPieces = sales.fold<int>(
        0, (s, x) => s + x.items.fold<int>(0, (a, i) => a + i.quantity));

    // نجمع الفواتير تحت أيامها ليقرأها صاحب المحل يوماً بيوم.
    final byDay = <String, List<Sale>>{};
    for (final sale in sales) {
      final key = _dayFormat.format(sale.timestamp);
      byDay.putIfAbsent(key, () => []).add(sale);
    }
    final days = byDay.keys.toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
          child: Row(
            children: [
              _stat('عدد الفواتير', '${sales.length}', const Color(0xFFA2829F)),
              const SizedBox(width: 8),
              _stat('القطع المباعة', '$totalPieces', const Color(0xFFC6A449)),
              const SizedBox(width: 8),
              _stat('إجمالي المبيع', totalValue.toStringAsFixed(0),
                  const Color(0xFF2E7D32)),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.only(bottom: 20),
            itemCount: days.length,
            itemBuilder: (context, dayIndex) {
              final day = days[dayIndex];
              final daySales = byDay[day]!;
              final dayTotal =
                  daySales.fold<double>(0, (s, x) => s + x.totalAmount);

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    color: const Color(0xFFA2829F).withOpacity(0.08),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(day,
                              style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF6A5C6B))),
                        ),
                        Text('${dayTotal.toStringAsFixed(0)} د.ج',
                            style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF6A5C6B))),
                      ],
                    ),
                  ),
                  ...daySales.map((sale) => _saleTile(context, sale)),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _saleTile(BuildContext context, Sale sale) {
    // العنوان أسماء المنتجات لا رقم الفاتورة — هذا هو المطلوب.
    final names = sale.items.map((e) => e.product.name).join('  +  ');
    final pieces = sale.items.fold<int>(0, (a, i) => a + i.quantity);

    return ListTile(
      dense: true,
      leading: CircleAvatar(
        radius: 18,
        backgroundColor: const Color(0xFFA2829F).withOpacity(0.12),
        child: Text(_timeFormat.format(sale.timestamp),
            style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: Color(0xFFA2829F))),
      ),
      title: Text(
        names.isEmpty ? 'فاتورة بلا منتجات' : names,
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        '${_timeFormat.format(sale.timestamp)} • $pieces قطعة • ${sale.paymentMethod}'
        '${(sale.customerName ?? '').isNotEmpty ? ' • ${sale.customerName}' : ''}',
        style: const TextStyle(fontSize: 11),
      ),
      trailing: Text('${sale.totalAmount.toStringAsFixed(0)} د.ج',
          style: const TextStyle(
              fontWeight: FontWeight.bold, fontSize: 13, color: Colors.green)),
      onTap: () => showInvoicePreview(context, sale),
    );
  }

  Widget _stat(String label, String value, Color color) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: color.withOpacity(0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withOpacity(0.22)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(
                      fontSize: 10, color: color, fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(value,
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: color)),
              ),
            ],
          ),
        ),
      );
}
