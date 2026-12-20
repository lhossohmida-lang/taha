import 'dart:async';

import '../../../sms/data/sms_events.dart';
import '../../../sms/domain/sms_logic.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../providers/credit_provider.dart';
import '../../data/credit_repository.dart';
import '../../domain/models/credit_account_model.dart';
import '../../../../shared/widgets/app_navigation_drawer.dart';
import '../../../../shared/widgets/section_search_field.dart';
import '../widgets/credit_receipt_card.dart';

class CreditAccountsScreen extends ConsumerStatefulWidget {
  const CreditAccountsScreen({super.key, this.receiptId});

  /// فاتورة كريدي مُسح وصلها: منتجاتها وصاحبها أعلى الشاشة.
  final String? receiptId;

  @override
  ConsumerState<CreditAccountsScreen> createState() =>
      _CreditAccountsScreenState();
}

class _CreditAccountsScreenState extends ConsumerState<CreditAccountsScreen> {
  String _query = '';
  bool _hideReceipt = false;

  List<CreditAccount> _filter(List<CreditAccount> accounts) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return accounts;
    return accounts
        .where((a) =>
            a.customerName.toLowerCase().contains(q) ||
            a.phoneNumber.toLowerCase().contains(q))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final accountsAsync = ref.watch(creditAccountsProvider);

    return Scaffold(
      drawer: const AppNavigationDrawer(),
      appBar: AppBar(
        title: const Text('حسابات الكريدي (الآجلة)'),
      ),
      body: Column(
        children: [
          if (widget.receiptId != null && !_hideReceipt)
            // منتجات الوصل أولاً، وقائمة الحسابات تبقى تحتها.
            Flexible(
              flex: 3,
              child: CreditReceiptCard(
                saleId: widget.receiptId!,
                onOpenAccount: (account) =>
                    _showAccountDetails(context, ref, account),
                onClose: () => setState(() => _hideReceipt = true),
              ),
            ),
          Expanded(
            flex: 2,
            child: accountsAsync.when(
        data: (all) {
          if (all.isEmpty) {
            return const Center(child: Text('لا توجد حسابات آجلة'));
          }
          final accounts = _filter(all);
          return Column(children: [
            SectionSearchField(
              hint: 'ابحث باسم الزبونة أو الهاتف...',
              resultCount: accounts.length,
              onChanged: (v) => setState(() => _query = v),
            ),
            if (accounts.isEmpty)
              const Expanded(
                  child: Center(
                      child: Text('لا يوجد حساب مطابق للبحث',
                          style: TextStyle(color: Colors.grey))))
            else
            Expanded(child: ListView.builder(
            itemCount: accounts.length,
            itemBuilder: (context, index) {
              final account = accounts[index];
              final isSettled = account.remainingAmount <= 0;

              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: isSettled ? Colors.green : Colors.orange,
                  child: const Icon(Icons.person, color: Colors.white),
                ),
                title: Text(account.customerName, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('المتبقي: ${account.remainingAmount.toStringAsFixed(2)} د.ج'),
                trailing: const Icon(Icons.arrow_forward_ios),
                onTap: () {
                  _showAccountDetails(context, ref, account);
                },
              );
            },
          )),
          ]);
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, st) => Center(child: Text('خطأ: $e')),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAddAccountDialog(context, ref),
        child: const Icon(Icons.add),
      ),
    );
  }

  void _showAddAccountDialog(BuildContext context, WidgetRef ref) {
    final nameController = TextEditingController();
    final phoneController = TextEditingController();
    final debtController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إضافة حساب جديد'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameController, decoration: const InputDecoration(labelText: 'اسم العميل')),
            TextField(controller: phoneController, decoration: const InputDecoration(labelText: 'رقم الهاتف')),
            TextField(
              controller: debtController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'قيمة الدين الأولية (إن وجدت)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () async {
              if (nameController.text.isNotEmpty) {
                final account = CreditAccount(
                  id: const Uuid().v4(),
                  customerName: nameController.text.trim(),
                  phoneNumber: phoneController.text.trim(),
                  totalDebt: double.tryParse(debtController.text) ?? 0.0,
                  paidAmount: 0.0,
                  createdAt: DateTime.now(),
                );
                await ref.read(creditRepositoryProvider).createAccount(account);
                if (context.mounted) Navigator.pop(context);
              }
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  void _showAccountDetails(BuildContext context, WidgetRef ref, CreditAccount account) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.7,
            child: Column(
              children: [
                AppBar(
                  title: Text(account.customerName),
                  automaticallyImplyLeading: false,
                  actions: [
                    IconButton(
                      key: const Key('credit-edit-phone'),
                      icon: const Icon(Icons.phone_outlined),
                      tooltip: account.phoneNumber.isEmpty
                          ? 'إضافة رقم الهاتف'
                          : 'رقم الهاتف: ${account.phoneNumber}',
                      onPressed: () => _editPhone(context, ref, account),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      tooltip: 'حذف الحساب',
                      onPressed: () async {
                        final confirm = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('تأكيد الحذف'),
                            content: const Text('هل أنت متأكد من حذف هذا الحساب نهائياً؟'),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
                              TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف', style: TextStyle(color: Colors.red))),
                            ],
                          ),
                        );
                        if (confirm == true) {
                          await ref.read(creditRepositoryProvider).deleteAccount(account.id);
                          if (context.mounted) Navigator.pop(context); // close bottom sheet
                        }
                      },
                    ),
                    IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('إجمالي الدين'),
                          Text(account.totalDebt.toStringAsFixed(2), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('المدفوع'),
                          Text(account.paidAmount.toStringAsFixed(2), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.green)),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('المتبقي'),
                          Text(account.remainingAmount.toStringAsFixed(2), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.red)),
                        ],
                      ),
                    ],
                  ),
                ),
                const Divider(),
                if (account.remainingAmount > 0)
                  Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: ElevatedButton.icon(
                      onPressed: () => _showAddPaymentDialog(context, ref, account),
                      icon: const Icon(Icons.payment),
                      label: const Text('تسجيل دفعة جديدة'),
                    ),
                  ),
                const Expanded(child: Center(child: Text('سجل الدفعات سيظهر هنا (يتطلب صفحة تفصيلية)'))),
              ],
            ),
          ),
        );
      },
    );
  }

  /// رقم الهاتف لرسائل الدين (التذكير، الدفعات).
  Future<void> _editPhone(
      BuildContext context, WidgetRef ref, CreditAccount account) async {
    final controller = TextEditingController(text: account.phoneNumber);
    String? error;
    final phone = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text('رقم هاتف ${account.customerName}'),
          content: TextField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              labelText: 'رقم الهاتف',
              hintText: '0550123456',
              errorText: error,
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء')),
            ElevatedButton(
              onPressed: () {
                final raw = controller.text.trim();
                if (raw.isEmpty) return Navigator.pop(ctx, '');
                final p = normalizePhone(raw);
                if (p == null) {
                  setState(() => error = 'رقم غير صحيح (مثال: 0550123456)');
                  return;
                }
                Navigator.pop(ctx, p);
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (phone == null) return;
    await ref.read(creditRepositoryProvider).updatePhone(account.id, phone);
    if (context.mounted) {
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(
        const SnackBar(content: Text('تم حفظ رقم الهاتف')),
      );
    }
  }

  void _showAddPaymentDialog(BuildContext context, WidgetRef ref, CreditAccount account) {
    final amountController = TextEditingController();
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تسجيل دفعة'),
        content: TextField(
          controller: amountController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'المبلغ'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () async {
              final amount = double.tryParse(amountController.text) ?? 0;
              if (amount > 0) {
                final payment = CreditPayment(
                  id: const Uuid().v4(),
                  accountId: account.id,
                  amountPaid: amount,
                  timestamp: DateTime.now(),
                  cashierId: 'current_user',
                  note: 'دفعة نقدية',
                );
                await ref.read(creditRepositoryProvider).addPayment(payment);
                // رسالة للزبون (إن كان نظام الرسائل مشغّلاً وله رقم).
                unawaited(ref.read(smsEventsProvider).debtPayment(
                      paymentId: payment.id,
                      name: account.customerName,
                      phone: account.phoneNumber,
                      amount: amount,
                      remainingAfter: account.remainingAmount - amount,
                    ));
                if (context.mounted) {
                  Navigator.pop(context); // close dialog
                  Navigator.pop(context); // close bottom sheet
                }
              }
            },
            child: const Text('تأكيد'),
          ),
        ],
      ),
    );
  }
}
