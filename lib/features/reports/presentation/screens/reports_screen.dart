import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../providers/reports_provider.dart';
import '../../../cashbox/data/cashbox_repository.dart';
import '../../../cashbox/domain/models/cash_transaction_model.dart';
import '../../../cashbox/presentation/providers/cashbox_provider.dart';
import '../../../cashbox/presentation/screens/cashbox_screen.dart';
import '../../../../shared/widgets/app_navigation_drawer.dart';
import '../../../sales/data/sales_repository.dart';
import '../../../sales/domain/models/sale_model.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../inventory/presentation/providers/inventory_provider.dart';
import '../../../../shared/utils/receipt_service.dart';
import '../../../../shared/widgets/invoice_preview_dialog.dart';
import '../../../settings/data/settings_repository.dart';
import '../widgets/stat_cards_grid.dart';
import 'product_history_screen.dart';

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  final _dateFormatter = DateFormat('yyyy-MM-dd');

  Future<void> _pickDateRange(BuildContext context) async {
    final start = ref.read(reportStartDateProvider);
    final end = ref.read(reportEndDateProvider);
    final DateTimeRange? picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      initialDateRange: DateTimeRange(start: start, end: end),
      locale: const Locale('ar', 'DZ'),
    );
    if (picked != null) {
      ref.read(reportStartDateProvider.notifier).setDate(picked.start);
      ref.read(reportEndDateProvider.notifier).setDate(DateTime(
        picked.end.year, picked.end.month, picked.end.day, 23, 59, 59
      ));
    }
  }

  void _setQuickRange(String range) {
    final now = DateTime.now();
    DateTime start;
    DateTime end = DateTime(now.year, now.month, now.day, 23, 59, 59);
    switch (range) {
      case 'today':
        start = DateTime(now.year, now.month, now.day);
        break;
      case 'week':
        start = now.subtract(Duration(days: now.weekday - 1));
        start = DateTime(start.year, start.month, start.day);
        break;
      case 'month':
        start = DateTime(now.year, now.month, 1);
        break;
      case 'year':
        start = DateTime(now.year, 1, 1);
        break;
      default:
        start = DateTime(now.year, now.month, now.day);
    }
    ref.read(reportStartDateProvider.notifier).setDate(start);
    ref.read(reportEndDateProvider.notifier).setDate(end);
  }

  void _showDeleteOldDataDialog(BuildContext context) {
    String selectedPeriod = '3_months';
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          return AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: Colors.red),
                SizedBox(width: 8),
                Text('حذف بيانات المبيعات القديمة', style: TextStyle(color: Colors.red)),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'سيتم حذف سجلات المبيعات القديمة نهائياً ولا يمكن التراجع عن هذه العملية.',
                  style: TextStyle(color: Colors.grey),
                ),
                const SizedBox(height: 16),
                const Text('احذف المبيعات الأقدم من:', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                ...{
                  '1_month': 'شهر واحد',
                  '3_months': '3 أشهر',
                  '6_months': '6 أشهر',
                  '1_year': 'سنة كاملة',
                }.entries.map((e) => RadioListTile<String>(
                  title: Text(e.value),
                  value: e.key,
                  groupValue: selectedPeriod,
                  onChanged: (v) => setDlgState(() => selectedPeriod = v!),
                  dense: true,
                )),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء'),
              ),
              ElevatedButton.icon(
                icon: const Icon(Icons.delete_forever),
                label: const Text('حذف نهائي'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  Navigator.pop(ctx);
                  final now = DateTime.now();
                  DateTime beforeDate;
                  switch (selectedPeriod) {
                    case '1_month':
                      beforeDate = DateTime(now.year, now.month - 1, now.day);
                      break;
                    case '6_months':
                      beforeDate = DateTime(now.year, now.month - 6, now.day);
                      break;
                    case '1_year':
                      beforeDate = DateTime(now.year - 1, now.month, now.day);
                      break;
                    default: // 3_months
                      beforeDate = DateTime(now.year, now.month - 3, now.day);
                  }
                  try {
                    final count = await ref.read(salesRepositoryProvider).deleteOldSales(beforeDate);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('تم حذف $count سجل مبيعات بنجاح ✓'),
                          backgroundColor: Colors.green,
                        ),
                      );
                      ref.invalidate(salesReportsProvider);
                    }
                  } catch (e) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('خطأ في الحذف: $e'), backgroundColor: Colors.red),
                      );
                    }
                  }
                },
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sales = ref.watch(filteredSalesProvider);
    final totalAmount = ref.watch(filteredSalesTotalProvider);
    final cashBalance = ref.watch(cashboxBalanceProvider);
    final start = ref.watch(reportStartDateProvider);
    final end = ref.watch(reportEndDateProvider);
    final salesAsync = ref.watch(salesReportsProvider);
    final inventoryAsync = ref.watch(inventoryProvider);
    final periodExpenses = ref.watch(filteredExpensesProvider).value ?? 0.0;
    final netProfit = ref.watch(netProfitProvider);
    final soldCapital = ref.watch(filteredSoldCapitalProvider);
    final withdrawals = ref.watch(filteredWithdrawalsProvider).value ?? const [];
    final ledger = ref.watch(ledgerProvider);
    final zakat = ref.watch(zakatProvider);
    final zakatBase = ref.watch(zakatBaseProvider);

    // Calculate total profit
    final totalProfit = sales.fold<double>(0.0, (sum, sale) {
      final saleProfit = sale.items.fold<double>(0.0, (itemSum, item) {
        return itemSum + ((item.unitPrice - item.product.purchasePrice) * item.quantity);
      });
      return sum + saleProfit;
    });

    // Calculate total capital
    final totalCapital = inventoryAsync.maybeWhen(
      data: (products) => products.fold<double>(0.0, (sum, product) => sum + (product.purchasePrice * product.quantity)),
      orElse: () => 0.0,
    );

    return Scaffold(
      drawer: const AppNavigationDrawer(),
      appBar: AppBar(
        title: const Text('التقارير'),
        backgroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_sweep_outlined, color: Colors.red),
            tooltip: 'حذف السجلات القديمة',
            onPressed: () => _showDeleteOldDataDialog(context),
          ),
          TextButton.icon(
            onPressed: () => _pickDateRange(context),
            icon: const Icon(Icons.calendar_month),
            label: Text(
              '${_dateFormatter.format(start)} → ${_dateFormatter.format(end)}',
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/images/logo_bg2.png'),
            fit: BoxFit.cover,
            opacity: 0.1,
          ),
        ),
        child: RefreshIndicator(
          onRefresh: () async {
          ref.invalidate(salesReportsProvider);
          ref.invalidate(inventoryProvider);
        },
        child: CustomScrollView(
          slivers: [
            // Quick date range buttons
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Wrap(
                  spacing: 8,
                  children: [
                    _QuickChip(label: 'اليوم', onTap: () => _setQuickRange('today')),
                    _QuickChip(label: 'هذا الأسبوع', onTap: () => _setQuickRange('week')),
                    _QuickChip(label: 'هذا الشهر', onTap: () => _setQuickRange('month')),
                    _QuickChip(label: 'هذه السنة', onTap: () => _setQuickRange('year')),
                  ],
                ),
              ),
            ),

            // خانة بحث كبيرة وواضحة عن منتج في كل السجل
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  elevation: 1.5,
                  shadowColor: Colors.black26,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const ProductHistoryScreen()),
                    ),
                    child: Container(
                      height: 60,
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFA2829F).withOpacity(0.35)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.manage_search,
                              color: Color(0xFFA2829F), size: 28),
                          const SizedBox(width: 14),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text('ابحث عن منتج في كل السجل',
                                    style: TextStyle(
                                        fontSize: 16, fontWeight: FontWeight.bold)),
                                Text('بالباركود أو الكاميرا أو الاسم — كل الأوقات',
                                    style: TextStyle(fontSize: 11, color: Colors.grey)),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_left,
                              color: Colors.grey.shade400, size: 26),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // بطاقات الملخّص: ثلاث يميناً وثلاث يساراً ورأس المال دائرياً وسطاً
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: StatCardsGrid(
                  right: [
                    StatCardData(
                      title: 'لروسات بعد المصاريف',
                      value: totalAmount - periodExpenses,
                      icon: Icons.account_balance,
                      color: const Color(0xFF2E7D32),
                      subtitle: 'المبيعات − المصاريف',
                    ),
                    StatCardData(
                      title: 'لكاس',
                      value: cashBalance,
                      icon: Icons.account_balance_wallet,
                      color: const Color(0xFFEF6C00),
                    ),
                    StatCardData(
                      title: 'الفائدة بعد المصاريف',
                      value: netProfit,
                      icon: Icons.savings,
                      color: const Color(0xFF00838F),
                      subtitle: 'المصاريف: ${periodExpenses.toStringAsFixed(0)} د.ج',
                    ),
                  ],
                  left: [
                    StatCardData(
                      title: 'لاروسات',
                      value: totalAmount,
                      icon: Icons.trending_up,
                      color: const Color(0xFF43A047),
                    ),
                    StatCardData(
                      title: 'الفائدة',
                      value: totalProfit,
                      icon: Icons.attach_money,
                      color: const Color(0xFF1E88E5),
                    ),
                    StatCardData(
                      title: 'راس المال المباع',
                      value: soldCapital,
                      icon: Icons.shopping_basket_outlined,
                      color: const Color(0xFF8E24AA),
                    ),
                  ],
                  center: StatCardData(
                    title: 'راس المال',
                    value: totalCapital,
                    icon: Icons.inventory,
                    color: const Color(0xFFA2829F),
                  ),
                  centerBack: StatCardData(
                    title: 'الزكاة',
                    value: zakat,
                    icon: Icons.volunteer_activism,
                    color: const Color(0xFF2E7D32),
                  ),
                  centerBackHint: 'الوعاء ${zakatBase.toStringAsFixed(0)} × 2.5٪',
                ),
              ),
            ),

            // أزرار صندوق النقود — أُدمجت هنا بدل خانة «لكاس» المستقلّة
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: () => showCashTransactionDialog(context, 'Income'),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('إيداع نقود'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: () => showCashTransactionDialog(context, 'Expense'),
                        icon: const Icon(Icons.remove, size: 18),
                        label: const Text('سحب نقود'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.orange,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: _closeDay,
                        icon: const Icon(Icons.lock_clock, size: 18),
                        label: const Text('إغلاق الصندوق'),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Section title
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  children: [
                    const Text('السجل', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.blue.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text('${sales.length} فاتورة',
                          style: const TextStyle(color: Colors.blue)),
                    ),
                    if (withdrawals.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.red.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text('${withdrawals.length} سحب',
                            style: const TextStyle(color: Colors.red)),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // Sales list
            salesAsync.when(
              data: (_) {
                if (ledger.isEmpty) {
                  return const SliverToBoxAdapter(
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Column(
                          children: [
                            Icon(Icons.receipt_long, size: 64, color: Colors.grey),
                            SizedBox(height: 16),
                            Text('لا توجد حركات في هذه الفترة',
                                style: TextStyle(color: Colors.grey)),
                          ],
                        ),
                      ),
                    ),
                  );
                }
                return SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final entry = ledger[index];
                      // السحوبات تُعرض كبطاقات حمراء باسم الحساب المستفيد.
                      if (!entry.isSale) {
                        return _WithdrawalCard(tx: entry.withdrawal!);
                      }
                      final sale = entry.sale!;
                      return Card(
                        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        child: ExpansionTile(
                          leading: CircleAvatar(
                            backgroundColor: _getPaymentColor(sale.paymentMethod).withOpacity(0.1),
                            child: Icon(Icons.receipt, color: _getPaymentColor(sale.paymentMethod)),
                          ),
                          title: Text(
                            sale.items.map((e) => e.product.name).join(' + '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                          subtitle: Text(
                            '${DateFormat('yyyy-MM-dd HH:mm').format(sale.timestamp)} • ${sale.paymentMethod}'
                            '${(sale.customerName ?? '').isNotEmpty ? ' • ${sale.customerName}' : ''}',
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${sale.totalAmount.toStringAsFixed(2)} د.ج',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                  color: _getPaymentColor(sale.paymentMethod),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.print, color: Color(0xFFA2829F)),
                                tooltip: 'إعادة طباعة الفاتورة',
                                onPressed: () => _reprintInvoice(sale),
                              ),
                              IconButton(
                                icon: const Icon(Icons.image_outlined, color: Colors.blueGrey),
                                tooltip: 'عرض صورة الفاتورة',
                                onPressed: () => showInvoicePreview(context, sale),
                              ),
                            ],
                          ),
                          children: [
                            ...sale.items.map((item) => ListTile(
                              dense: true,
                              title: Text(item.product.name),
                              subtitle: Text('${item.unitPrice.toStringAsFixed(2)} د.ج × ${item.quantity}'),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text('${item.total.toStringAsFixed(2)} د.ج', style: const TextStyle(fontWeight: FontWeight.bold)),
                                  const SizedBox(width: 8),
                                  IconButton(
                                    icon: const Icon(Icons.undo, color: Colors.red, size: 20),
                                    tooltip: 'إرجاع المنتج',
                                    onPressed: () => _showReturnDialog(context, sale, item),
                                  ),
                                ],
                              ),
                            )),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'طريقة الدفع: ${sale.paymentMethod}',
                                    style: TextStyle(color: _getPaymentColor(sale.paymentMethod), fontWeight: FontWeight.bold),
                                  ),
                                  Row(
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.delete_outline, color: Colors.red),
                                        tooltip: 'حذف الفاتورة من السجل',
                                        onPressed: () => _deleteSale(sale),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                    'المجموع: ${sale.totalAmount.toStringAsFixed(2)} د.ج',
                                      style: const TextStyle(fontWeight: FontWeight.bold),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                    childCount: ledger.length,
                  ),
                );
              },
              loading: () => const SliverToBoxAdapter(
                child: Center(child: Padding(
                  padding: EdgeInsets.all(32),
                  child: CircularProgressIndicator(),
                )),
              ),
              error: (e, st) => SliverToBoxAdapter(
                child: Center(child: Text('خطأ: $e')),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        ),
      ),
      ),
    );
  }

  /// إغلاق الصندوق: يبدأ يوماً محاسبياً جديداً فوراً.
  ///
  /// نسجّل لحظة الإغلاق، فتصير كل الأرقام في التقارير محسوبة من تلك اللحظة
  /// لا من منتصف الليل — أي أن كل شيء يعود إلى الصفر مباشرة.
  Future<void> _closeDay() async {
    final balance = ref.read(cashboxBalanceProvider);

    final keepController = TextEditingController(text: '0');
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.lock_clock, color: Colors.orange),
            SizedBox(width: 8),
            Expanded(child: Text('إغلاق الصندوق')),
          ],
        ),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('الرصيد الحالي: ${balance.toStringAsFixed(2)} د.ج',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              TextField(
                controller: keepController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'المبلغ الذي تتركه في الصندوق للغد (د.ج)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'سيُسجَّل سحب بالباقي، وتبدأ التقارير يوماً جديداً من هذه اللحظة '
                'فوراً — كل الأرقام تعود إلى الصفر دون انتظار منتصف الليل.\n'
                'الفواتير القديمة تبقى محفوظة ويمكن رؤيتها بتغيير الفترة.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange, foregroundColor: Colors.white),
            icon: const Icon(Icons.lock_clock),
            label: const Text('إغلاق وبدء يوم جديد'),
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final keep = double.tryParse(keepController.text) ?? 0;
    final withdraw = balance - keep;
    final now = DateTime.now();

    try {
      if (withdraw > 0) {
        await ref.read(cashboxRepositoryProvider).addTransaction(CashTransaction(
              id: const Uuid().v4(),
              type: 'Withdrawal',
              amount: withdraw,
              note: 'إغلاق الصندوق — سحب الأرباح',
              timestamp: now,
              userId: ref.read(currentUserProvider).value?.uid ?? 'unknown',
            ));
      }

      await ref.read(settingsRepositoryProvider).closeDay(now);

      // التقارير تبدأ من لحظة الإغلاق.
      ref.read(reportStartDateProvider.notifier).setDate(now);
      ref.read(reportEndDateProvider.notifier)
          .setDate(DateTime(now.year, now.month, now.day, 23, 59, 59));

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(withdraw > 0
              ? 'أُغلق الصندوق وسُحب ${withdraw.toStringAsFixed(2)} د.ج — بدأ يوم جديد ✓'
              : 'أُغلق الصندوق — بدأ يوم جديد ✓'),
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

  /// حذف الفاتورة نهائياً: ترجع منتجاتها إلى المخزون وتُحذف حركتها من
  /// صندوق النقود ومن سجل التقارير معاً.
  Future<void> _deleteSale(Sale sale) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red),
            SizedBox(width: 8),
            Expanded(child: Text('حذف الفاتورة', style: TextStyle(color: Colors.red))),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('فاتورة ${ReceiptService.invoiceNumber(sale)} '
                'بقيمة ${sale.totalAmount.toStringAsFixed(2)} د.ج'),
            const SizedBox(height: 12),
            const Text('سيتم:', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            const Text('• إرجاع كل المنتجات إلى المخزون'),
            const Text('• حذف الحركة من صندوق النقود'),
            const Text('• حذف الفاتورة من سجل التقارير'),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.delete_forever),
            label: const Text('حذف نهائي'),
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await ref.read(salesRepositoryProvider).deleteSaleEverywhere(sale);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('تم حذف الفاتورة وإرجاع المنتجات إلى المخزون ✓'),
          backgroundColor: Colors.green,
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطأ في الحذف: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  /// إعادة طباعة الفاتورة مباشرة على الطابعة الافتراضية.
  Future<void> _reprintInvoice(Sale sale) async {
    try {
      final silent = await ReceiptService.printReceipt(
        sale,
        settings: ref.read(printSettingsProvider),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(silent
              ? 'تمت إعادة طباعة الفاتورة ✓'
              : 'تم إرسال الفاتورة إلى الطابعة'),
          backgroundColor: Colors.green,
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('خطأ في الطباعة: $e'),
          backgroundColor: Colors.red,
        ));
      }
    }
  }

  void _showReturnDialog(BuildContext context, Sale sale, SaleItem item) {
    int quantityToReturn = 1;
    bool isProcessing = false;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: const Text('إرجاع منتج'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('المنتج: ${item.product.name}'),
                  const SizedBox(height: 16),
                  if (item.quantity > 1) ...[
                    const Text('الكمية المراد إرجاعها:'),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.remove_circle_outline),
                          onPressed: () {
                            if (quantityToReturn > 1) setState(() => quantityToReturn--);
                          },
                        ),
                        Text('$quantityToReturn', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        IconButton(
                          icon: const Icon(Icons.add_circle_outline),
                          onPressed: () {
                            if (quantityToReturn < item.quantity) setState(() => quantityToReturn++);
                          },
                        ),
                      ],
                    ),
                  ] else
                    const Text('هل أنت متأكد من إرجاع هذا المنتج؟'),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: isProcessing ? null : () => Navigator.pop(context),
                  child: const Text('إلغاء'),
                ),
                ElevatedButton(
                  onPressed: isProcessing
                      ? null
                      : () async {
                          setState(() => isProcessing = true);
                          try {
                            final currentUserId = ref.read(currentUserProvider).value?.uid ?? 'unknown';
                            await ref.read(salesRepositoryProvider).returnProductFromSale(
                              sale: sale,
                              returnedItem: item,
                              returnQuantity: quantityToReturn,
                              currentUserId: currentUserId,
                            );
                            if (ctx.mounted) {
                              Navigator.pop(ctx);
                              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم الإرجاع بنجاح')));
                            }
                          } catch (e) {
                            if (ctx.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('خطأ: $e'), backgroundColor: Colors.red));
                            }
                          } finally {
                            if (ctx.mounted) setState(() => isProcessing = false);
                          }
                        },
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                  child: isProcessing 
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Text('تأكيد الإرجاع', style: TextStyle(color: Colors.white)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Color _getPaymentColor(String method) {
    switch (method) {
      case 'نقدًا': return Colors.green;
      case 'كريدي': return Colors.orange;
      case 'فارسمون': return Colors.purple;
      default: return Colors.blue;
    }
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final Color color;
  final String? subtitle;

  const _StatCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.color,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.07),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600))),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              value,
              style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.bold),
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(subtitle!, style: TextStyle(color: color.withOpacity(0.75), fontSize: 10)),
          ],
        ],
      ),
    );
  }
}

class _QuickChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _QuickChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      onPressed: onTap,
      backgroundColor: Colors.blue.withOpacity(0.1),
      side: BorderSide(color: Colors.blue.withOpacity(0.3)),
    );
  }
}


/// سحب من الصندوق معروضاً كفاتورة داخل سجل التقارير.
class _WithdrawalCard extends ConsumerWidget {
  final CashTransaction tx;

  const _WithdrawalCard({required this.tx});

  static final _dateFormat = DateFormat('yyyy-MM-dd HH:mm');

  String get _accountLabel {
    final name = (tx.recipientName ?? '').trim();
    if (name.isNotEmpty) {
      return tx.recipientType == 'employee' ? 'العامل: $name' : 'حساب: $name';
    }
    return tx.note.trim().isNotEmpty ? tx.note.trim() : 'سحب من الصندوق';
  }

  String get _typeLabel {
    switch (tx.type) {
      case 'Withdrawal':
        return 'سحب';
      case 'Expense':
        return 'مصروف';
      default:
        return tx.type;
    }
  }

  /// حذف السحب وإرجاع قيمته: تُحذف الحركة من الصندوق فيعود الرصيد كما كان،
  /// ويُنقص المبلغ من مجموع حساب المصروف أو من سحوبات العامل.
  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(children: [
          Icon(Icons.warning_amber_rounded, color: Colors.red),
          SizedBox(width: 8),
          Expanded(child: Text('حذف السحب', style: TextStyle(color: Colors.red))),
        ]),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('حذف «\$_accountLabel» بمبلغ \${tx.amount.toStringAsFixed(2)} د.ج؟'),
            const SizedBox(height: 10),
            const Text(
              'سيعود المبلغ إلى الصندوق ويُنقص من مجموع الحساب المرتبط به.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red, foregroundColor: Colors.white),
            icon: const Icon(Icons.delete_forever),
            label: const Text('حذف وإرجاع المبلغ'),
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );

    if (ok != true) return;

    try {
      await ref.read(cashboxRepositoryProvider).deleteTransaction(tx.id);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('تم حذف السحب وإرجاع \${tx.amount.toStringAsFixed(2)} د.ج ✓'),
          backgroundColor: Colors.green,
        ));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطأ في الحذف: \$e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasAccount = (tx.recipientName ?? '').trim().isNotEmpty;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ExpansionTile(
        leading: CircleAvatar(
          backgroundColor: Colors.red.withOpacity(0.10),
          child: const Icon(Icons.arrow_upward, color: Colors.red, size: 20),
        ),
        title: Text(
          _accountLabel,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          '${_dateFormat.format(tx.timestamp)} • $_typeLabel',
          style: const TextStyle(fontSize: 12),
        ),
        trailing: Text(
          '- ${tx.amount.toStringAsFixed(2)} د.ج',
          style: const TextStyle(
              fontWeight: FontWeight.bold, fontSize: 15, color: Colors.red),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(height: 1),
          const SizedBox(height: 8),
          _row('النوع', _typeLabel),
          _row('المبلغ', '${tx.amount.toStringAsFixed(2)} د.ج'),
          _row('التاريخ', _dateFormat.format(tx.timestamp)),
          if (hasAccount)
            _row(tx.recipientType == 'employee' ? 'العامل' : 'حساب المصروف',
                tx.recipientName!)
          else
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: Text(
                'هذا السحب غير مرتبط بأي حساب — اربطه عند التسجيل ليظهر باسمه.',
                style: TextStyle(fontSize: 11, color: Colors.orange),
              ),
            ),
          if (tx.note.trim().isNotEmpty) _row('ملاحظة', tx.note.trim()),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red,
                side: const BorderSide(color: Colors.red),
                visualDensity: VisualDensity.compact,
              ),
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text('حذف وإرجاع المبلغ'),
              onPressed: () => _confirmDelete(context, ref),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 1.5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 100,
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
}
