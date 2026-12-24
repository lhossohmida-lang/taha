import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../providers/cashbox_provider.dart';
import '../../../reports/presentation/providers/reports_provider.dart'
    show kProfitWithdrawalType;
import '../../data/cashbox_repository.dart';
import '../../domain/models/cash_transaction_model.dart';
import '../../../../shared/widgets/app_navigation_drawer.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../sales/data/sales_repository.dart';
import '../../../sales/domain/models/sale_model.dart';

class CashboxScreen extends ConsumerWidget {
  const CashboxScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final transactionsAsync = ref.watch(cashTransactionsProvider);
    final balance = ref.watch(cashboxBalanceProvider);

    return Scaffold(
      drawer: const AppNavigationDrawer(),
      appBar: AppBar(
        title: const Text('صندوق النقود'),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_sweep_outlined, color: Colors.red),
            tooltip: 'حذف السجلات القديمة',
            onPressed: () => _showDeleteOldRecordsDialog(context, ref),
          ),
        ],
      ),
      body: Column(
        children: [
          // Balance Card
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24.0),
            color: Theme.of(context).colorScheme.primaryContainer,
            child: Column(
              children: [
                const Text('الرصيد الحالي', style: TextStyle(fontSize: 18)),
                const SizedBox(height: 8),
                Text(
                  '${balance.toStringAsFixed(2)} د.ج',
                  style: const TextStyle(fontSize: 36, fontWeight: FontWeight.bold, color: Colors.blue),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    ElevatedButton.icon(
                      onPressed: () => _showAddTransactionDialog(context, ref, 'Income'),
                      icon: const Icon(Icons.add),
                      label: const Text('إيداع'),
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                    ),
                    ElevatedButton.icon(
                      onPressed: () => _showAddTransactionDialog(context, ref, 'Expense'),
                      icon: const Icon(Icons.remove),
                      label: const Text('سحب / مصروف'),
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => _showCloseCashboxDialog(context, ref, balance),
                    icon: const Icon(Icons.lock_clock),
                    label: const Text('إغلاق الصندوق لليوم'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.orange, 
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12)
                    ),
                  ),
                ),
              ],
            ),
          ),
          
          // Transactions List
          Expanded(
            child: transactionsAsync.when(
              data: (transactions) {
                if (transactions.isEmpty) {
                  return const Center(child: Text('لا توجد حركات نقدية بعد'));
                }
                return ListView.builder(
                  itemCount: transactions.length,
                  itemBuilder: (context, index) {
                    final tx = transactions[index];
                    final isIncome = tx.type == 'Income' || tx.type == 'Initial';
                    final phone = MediaQuery.sizeOf(context).width < 600;
                    final amountText =
                        '${isIncome ? "+" : "-"} ${tx.amount.toStringAsFixed(2)} د.ج';
                    return ListTile(
                      leading: Icon(
                        isIncome ? Icons.arrow_downward : Icons.arrow_upward,
                        color: isIncome ? Colors.green : Colors.red,
                      ),
                      title: Text(tx.note.isNotEmpty ? tx.note : (isIncome ? 'إيداع' : 'سحب')),
                      // في الهاتف ينزل المبلغ تحت الملاحظة كي لا يعصرها.
                      subtitle: Text.rich(TextSpan(children: [
                        TextSpan(
                            text: tx.timestamp.toString().substring(0, 16)),
                        if (phone)
                          TextSpan(
                            text: '\n$amountText',
                            style: TextStyle(
                              color: isIncome ? Colors.green : Colors.red,
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                      ])),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!phone) Text(
                            amountText,
                            style: TextStyle(
                              color: isIncome ? Colors.green : Colors.red,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, color: Colors.red),
                            tooltip: tx.isFromSale
                                ? 'حذف الفاتورة وإرجاع المنتجات للمخزون'
                                : 'حذف هذه الحركة',
                            onPressed: () => _deleteTransaction(context, ref, tx),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, st) => Center(child: Text('خطأ: $e')),
            ),
          ),
        ],
      ),
    );
  }

  /// حذف حركة واحدة من صندوق النقود.
  ///
  /// إذا كانت الحركة ناتجة عن بيعة، يُحذف كل شيء معاً: الفاتورة من التقارير،
  /// الحركة من الصندوق، وتُرجَع المنتجات إلى المخزون.
  Future<void> _deleteTransaction(
    BuildContext context,
    WidgetRef ref,
    CashTransaction tx,
  ) async {
    Sale? linkedSale;
    if (tx.isFromSale) {
      try {
        linkedSale = await ref.read(salesRepositoryProvider).getSale(tx.saleId!);
      } catch (_) {
        linkedSale = null;
      }
    }

    if (!context.mounted) return;

    final isSaleDelete = linkedSale != null;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red),
            SizedBox(width: 8),
            Expanded(child: Text('تأكيد الحذف', style: TextStyle(color: Colors.red))),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tx.note.isNotEmpty ? tx.note : 'حركة نقدية'),
            Text('${tx.amount.toStringAsFixed(2)} د.ج',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            if (isSaleDelete) ...[
              const Text('هذه الحركة مرتبطة بفاتورة. سيتم:',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              const Text('• إرجاع كل المنتجات إلى المخزون'),
              const Text('• حذف الفاتورة من سجل التقارير'),
              const Text('• حذف الحركة من صندوق النقود'),
            ] else
              const Text('سيتم حذف هذه الحركة نهائياً من صندوق النقود.',
                  style: TextStyle(color: Colors.grey)),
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
      if (isSaleDelete) {
        await ref.read(salesRepositoryProvider).deleteSaleEverywhere(linkedSale);
      } else {
        await ref.read(cashboxRepositoryProvider).deleteTransaction(tx.id);
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(isSaleDelete
              ? 'تم حذف الفاتورة وإرجاع المنتجات إلى المخزون ✓'
              : 'تم حذف الحركة ✓'),
          backgroundColor: Colors.green,
        ));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطأ في الحذف: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _showAddTransactionDialog(BuildContext context, WidgetRef ref, String type) {
    showDialog(
      context: context,
      builder: (context) => _AddTransactionDialog(type: type),
    );
  }

  void _showCloseCashboxDialog(BuildContext context, WidgetRef ref, double currentBalance) {
    showDialog(
      context: context,
      builder: (context) => _CloseCashboxDialog(currentBalance: currentBalance),
    );
  }

  void _showDeleteOldRecordsDialog(BuildContext context, WidgetRef ref) {
    String selectedPeriod = '3_months';
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          return AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: Colors.red),
                SizedBox(width: 8),
                Text('حذف السجلات القديمة', style: TextStyle(color: Colors.red)),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'سيتم حذف سجلات صندوق النقود القديمة نهائياً ولا يمكن التراجع عن هذه العملية.',
                  style: TextStyle(color: Colors.grey),
                ),
                const SizedBox(height: 16),
                const Text('احذف السجلات الأقدم من:', style: TextStyle(fontWeight: FontWeight.bold)),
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
                  onChanged: (v) => setState(() => selectedPeriod = v!),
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
                    final count = await ref.read(cashboxRepositoryProvider).deleteOldTransactions(beforeDate);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('تم حذف $count سجل بنجاح ✓'),
                          backgroundColor: Colors.green,
                        ),
                      );
                    }
                  } catch (e) {
                    if (context.mounted) {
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
}

/// نافذة إيداع/سحب نقدي — تُستدعى أيضاً من شاشة التقارير بعد دمج «لكاس» فيها.
Future<void> showCashTransactionDialog(BuildContext context, String type) {
  return showDialog(
    context: context,
    builder: (_) => _AddTransactionDialog(type: type),
  );
}

class _AddTransactionDialog extends ConsumerStatefulWidget {
  final String type;
  const _AddTransactionDialog({required this.type});

  @override
  ConsumerState<_AddTransactionDialog> createState() => _AddTransactionDialogState();
}

class _AddTransactionDialogState extends ConsumerState<_AddTransactionDialog> {
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();
  
  String? _selectedRecipientId;
  String? _selectedRecipientType; // 'employee' or 'expense_account'
  bool _isLoading = false;

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // If it's an expense, we need to show the combined list of employees and expense accounts
    // For simplicity, we can just let them type a note, or pick an account.
    // To get the data, we'd normally use providers, but here we can just do a one-off fetch
    // or use existing providers. Let's assume we fetch them when typing or we just show a text field 
    // for Name that also searches Firestore.

    return AlertDialog(
      title: Text(widget.type == 'Income' ? 'إيداع نقدي' : 'سحب / مصروف'),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _amountController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'المبلغ', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 16),
            if (widget.type == 'Expense') ...[
              const Text('اختر حساب المستفيد (عامل أو مصروف) أو اكتب ملاحظة:'),
              const SizedBox(height: 8),
              // قائمة صريحة بدل Autocomplete: النسخة السابقة كانت تضيف
              // مستمعاً على كل إعادة رسم يمسح الحساب المختار، فيُحفظ السحب
              // بلا اسم حساب إطلاقاً.
              _RecipientPicker(
                selectedId: _selectedRecipientId,
                onSelected: (id, name, type) {
                  setState(() {
                    _selectedRecipientId = id;
                    _selectedRecipientType = type;
                    _noteController.text = name;
                  });
                },
                onCleared: () {
                  setState(() {
                    _selectedRecipientId = null;
                    _selectedRecipientType = null;
                  });
                },
                noteController: _noteController,
              ),
            ] else ...[
              TextField(
                controller: _noteController,
                decoration: const InputDecoration(labelText: 'ملاحظة', border: OutlineInputBorder()),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        ElevatedButton(
          onPressed: _isLoading ? null : () async {
            final amount = double.tryParse(_amountController.text) ?? 0;
            if (amount > 0) {
              setState(() => _isLoading = true);
              try {
                final tx = CashTransaction(
                  id: const Uuid().v4(),
                  type: widget.type,
                  amount: amount,
                  note: _noteController.text.trim(),
                  timestamp: DateTime.now(),
                  userId: 'current_user',
                  recipientId: _selectedRecipientId,
                  recipientName: _selectedRecipientId != null ? _noteController.text.trim() : null,
                  recipientType: _selectedRecipientType,
                );
                await ref.read(cashboxRepositoryProvider).addTransaction(tx);
                if (context.mounted) Navigator.pop(context);
              } catch (e) {
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('خطأ: $e')));
              } finally {
                if (mounted) setState(() => _isLoading = false);
              }
            }
          },
          child: _isLoading ? const CircularProgressIndicator() : const Text('حفظ'),
        ),
      ],
    );
  }
}

class _CloseCashboxDialog extends ConsumerStatefulWidget {
  final double currentBalance;
  const _CloseCashboxDialog({required this.currentBalance});

  @override
  ConsumerState<_CloseCashboxDialog> createState() => _CloseCashboxDialogState();
}

class _CloseCashboxDialogState extends ConsumerState<_CloseCashboxDialog> {
  final _keepAmountController = TextEditingController();
  double _withdrawnAmount = 0.0;

  @override
  void initState() {
    super.initState();
    _withdrawnAmount = widget.currentBalance; // default is withdraw everything
    _keepAmountController.text = '0';
    _keepAmountController.addListener(_calculate);
  }

  void _calculate() {
    final keepAmount = double.tryParse(_keepAmountController.text) ?? 0.0;
    setState(() {
      _withdrawnAmount = widget.currentBalance - keepAmount;
    });
  }

  @override
  void dispose() {
    _keepAmountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('إغلاق الصندوق'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('الرصيد الفعلي الآن: ${widget.currentBalance.toStringAsFixed(2)} د.ج', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 16),
          TextField(
            controller: _keepAmountController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'المبلغ المراد تركه للغد (د.ج)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.red.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              children: [
                const Text('المبلغ الذي ستأخذه معك:', style: TextStyle(color: Colors.red)),
                Text(
                  '${_withdrawnAmount.toStringAsFixed(2)} د.ج',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 24, color: Colors.red),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        ElevatedButton(
          onPressed: _withdrawnAmount < 0 ? null : () async {
            if (_withdrawnAmount > 0) {
              final tx = CashTransaction(
                id: const Uuid().v4(),
                // سحب أرباح لا مصروف — لا يُنقص الفائدة بعد المصاريف.
                type: kProfitWithdrawalType,
                amount: _withdrawnAmount,
                note: 'سحب أرباح / إغلاق الصندوق',
                timestamp: DateTime.now(),
                userId: 'current_user',
              );
              await ref.read(cashboxRepositoryProvider).addTransaction(tx);
            }
            if (context.mounted) {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إغلاق الصندوق وتسجيل السحب')));
            }
          },
          style: ElevatedButton.styleFrom(backgroundColor: Colors.orange, foregroundColor: Colors.white),
          child: const Text('تأكيد الإغلاق'),
        ),
      ],
    );
  }
}


/// اختيار المستفيد من السحب: عامل أو حساب مصروف.
class _RecipientPicker extends ConsumerStatefulWidget {
  final String? selectedId;
  final void Function(String id, String name, String type) onSelected;
  final VoidCallback onCleared;
  final TextEditingController noteController;

  const _RecipientPicker({
    required this.selectedId,
    required this.onSelected,
    required this.onCleared,
    required this.noteController,
  });

  @override
  ConsumerState<_RecipientPicker> createState() => _RecipientPickerState();
}

class _RecipientPickerState extends ConsumerState<_RecipientPicker> {
  List<Map<String, String>> _all = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final storeId = ref.read(storeIdProvider) ?? '';
      final storeRef = FirebaseFirestore.instance.collection('stores').doc(storeId);

      final users = await storeRef.collection('users').get();
      final expenses = await storeRef.collection('expense_accounts').get();

      final list = <Map<String, String>>[
        for (final d in users.docs)
          {'id': d.id, 'name': (d.data()['name'] ?? '').toString(), 'type': 'employee'},
        for (final d in expenses.docs)
          {
            'id': d.id,
            'name': (d.data()['name'] ?? '').toString(),
            'type': 'expense_account'
          },
      ]..removeWhere((e) => (e['name'] ?? '').isEmpty);

      if (mounted) setState(() { _all = list; _loading = false; });
    } catch (e) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = widget.noteController.text.trim().toLowerCase();
    final matches = query.isEmpty
        ? _all
        : _all.where((e) => e['name']!.toLowerCase().contains(query)).toList();

    final selected = widget.selectedId == null
        ? null
        : _all.where((e) => e['id'] == widget.selectedId).firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: widget.noteController,
          decoration: InputDecoration(
            labelText: 'الاسم أو الملاحظة',
            border: const OutlineInputBorder(),
            suffixIcon: widget.selectedId == null
                ? null
                : IconButton(
                    icon: const Icon(Icons.clear),
                    tooltip: 'إلغاء ربط الحساب',
                    onPressed: () {
                      widget.onCleared();
                      setState(() {});
                    },
                  ),
          ),
          onChanged: (_) {
            if (widget.selectedId != null) widget.onCleared();
            setState(() {});
          },
        ),
        if (selected != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              children: [
                const Icon(Icons.link, size: 15, color: Colors.green),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'مرتبط بـ ${selected['type'] == 'employee' ? 'العامل' : 'حساب المصروف'}'
                    ' «${selected['name']}»',
                    style: const TextStyle(fontSize: 11, color: Colors.green),
                  ),
                ),
              ],
            ),
          ),
        if (_loading)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: LinearProgressIndicator(minHeight: 2),
          )
        else if (widget.selectedId == null && matches.isNotEmpty) ...[
          const SizedBox(height: 6),
          const Text('اختر الحساب لتُسجَّل العملية باسمه:',
              style: TextStyle(fontSize: 11, color: Colors.grey)),
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 150),
            child: Material(
              color: Colors.transparent,
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: matches.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  final item = matches[i];
                  final isEmployee = item['type'] == 'employee';
                  return ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    leading: Icon(
                      isEmployee ? Icons.person : Icons.receipt_long,
                      size: 18,
                      color: isEmployee ? Colors.blue : const Color(0xFFA2829F),
                    ),
                    title: Text(item['name']!, style: const TextStyle(fontSize: 13)),
                    subtitle: Text(isEmployee ? 'عامل' : 'حساب مصروف',
                        style: const TextStyle(fontSize: 10)),
                    onTap: () => widget.onSelected(
                        item['id']!, item['name']!, item['type']!),
                  );
                },
              ),
            ),
          ),
        ],
      ],
    );
  }
}
