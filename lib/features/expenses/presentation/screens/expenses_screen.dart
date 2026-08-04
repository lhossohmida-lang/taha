import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import '../providers/expense_provider.dart';
import '../../../../shared/widgets/app_navigation_drawer.dart';
import '../../../../shared/widgets/glass_container.dart';
import '../../domain/models/expense_account_model.dart';
import '../../data/expense_repository.dart';

class ExpensesScreen extends ConsumerWidget {
  const ExpensesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expensesAsync = ref.watch(expenseAccountsProvider);

    return Scaffold(
      extendBodyBehindAppBar: true,
      drawer: const AppNavigationDrawer(),
      appBar: AppBar(
        title: const Text('المصروف'),
        backgroundColor: Colors.transparent,
      ),
      body: Container(
        color: Colors.transparent,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('حسابات المصروف', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                    ElevatedButton.icon(
                      onPressed: () => _showAddAccountDialog(context, ref),
                      icon: const Icon(Icons.add),
                      label: const Text('إضافة حساب'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: expensesAsync.when(
                    data: (accounts) {
                      if (accounts.isEmpty) {
                        return const Center(child: Text('لا توجد حسابات مصروف بعد'));
                      }
                      return ListView.builder(
                        itemCount: accounts.length,
                        itemBuilder: (context, index) {
                          final account = accounts[index];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12.0),
                            child: GlassContainer(
                              padding: const EdgeInsets.all(16),
                              child: ListTile(
                                leading: const CircleAvatar(
                                  backgroundColor: Color(0xFFE57373),
                                  child: Icon(Icons.account_balance_wallet, color: Colors.white),
                                ),
                                title: Text(account.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                                subtitle: Text('إجمالي المصاريف: ${account.totalExpenses.toStringAsFixed(2)} د.ج'),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () {
                                  context.push('/expenses/${account.id}', extra: account);
                                },
                              ),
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
          ),
        ),
      ),
    );
  }

  void _showAddAccountDialog(BuildContext context, WidgetRef ref) {
    final nameController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إضافة حساب مصروف جديد'),
        content: TextField(
          controller: nameController,
          decoration: const InputDecoration(
            labelText: 'اسم الحساب (مثال: كهرباء، نقل، اسم شخص...)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () async {
              final name = nameController.text.trim();
              if (name.isNotEmpty) {
                final account = ExpenseAccount(
                  id: const Uuid().v4(),
                  name: name,
                  totalExpenses: 0.0,
                  createdAt: DateTime.now(),
                );
                await ref.read(expenseRepositoryProvider).addExpenseAccount(account);
                if (context.mounted) Navigator.pop(context);
              }
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }
}
