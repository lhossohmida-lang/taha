import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../../shared/widgets/app_navigation_drawer.dart';
import '../../data/customer_repository.dart';
import '../../domain/models/customer_model.dart';
import '../providers/customer_provider.dart';

const _gold = Color(0xFFC6A449);

class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key});

  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends ConsumerState<CustomersScreen> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Customer> _filter(List<Customer> customers) {
    final search = _query.trim().toLowerCase();
    if (search.isEmpty) return customers;
    return customers
        .where((c) =>
            c.name.toLowerCase().contains(search) ||
            c.phoneNumber.toLowerCase().contains(search))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final customersAsync = ref.watch(customersProvider);
    final regular = _filter(ref.watch(regularCustomersProvider));
    final vip = _filter(ref.watch(vipCustomersProvider));

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        drawer: const AppNavigationDrawer(),
        appBar: AppBar(
          title: const Text('الزبائن'),
          backgroundColor: Colors.white,
          elevation: 0,
          bottom: TabBar(
            labelColor: const Color(0xFFA2829F),
            unselectedLabelColor: Colors.grey,
            indicatorColor: const Color(0xFFA2829F),
            tabs: [
              Tab(
                icon: const Icon(Icons.people_outline),
                text: 'زبائن عاديون (${regular.length})',
              ),
              Tab(
                icon: const Icon(Icons.workspace_premium),
                text: 'زبائن VIP (${vip.length})',
              ),
            ],
          ),
        ),
        body: Column(
          children: [
            // خانة البحث عن زبون بالاسم أو رقم الهاتف
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: TextField(
                controller: _searchController,
                textInputAction: TextInputAction.search,
                style: const TextStyle(color: Color(0xFF4A3546)),
                decoration: InputDecoration(
                  hintText: 'ابحث عن زبون بالاسم أو الهاتف...',
                  hintStyle: const TextStyle(color: Colors.grey),
                  prefixIcon: const Icon(Icons.search, color: Colors.grey),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.clear, color: Colors.grey),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                        ),
                  filled: true,
                  fillColor: Colors.white.withOpacity(0.85),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
                onChanged: (value) => setState(() => _query = value),
              ),
            ),
            Expanded(
              child: customersAsync.when(
                data: (_) => TabBarView(
                  children: [
                    _CustomerList(
                      customers: regular,
                      emptyLabel: _query.trim().isEmpty
                          ? 'لا يوجد زبائن عاديون بعد'
                          : 'لا يوجد زبون مطابق للبحث',
                    ),
                    _CustomerList(
                      customers: vip,
                      emptyLabel: _query.trim().isEmpty
                          ? 'لا يوجد زبائن VIP بعد'
                          : 'لا يوجد زبون مطابق للبحث',
                    ),
                  ],
                ),
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('خطأ: $e')),
              ),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => showCustomerEditorDialog(context, ref),
          icon: const Icon(Icons.person_add),
          label: const Text('إضافة زبون'),
        ),
      ),
    );
  }
}

class _CustomerList extends ConsumerWidget {
  final List<Customer> customers;
  final String emptyLabel;

  const _CustomerList({required this.customers, required this.emptyLabel});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (customers.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.people_outline, size: 64, color: Colors.grey),
            const SizedBox(height: 12),
            Text(emptyLabel, style: const TextStyle(color: Colors.grey)),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: customers.length,
      itemBuilder: (context, index) {
        final customer = customers[index];
        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: customer.isVip
                  ? _gold.withOpacity(0.18)
                  : const Color(0xFFA2829F).withOpacity(0.12),
              child: Icon(
                customer.isVip ? Icons.workspace_premium : Icons.person,
                color: customer.isVip ? const Color(0xFFB8860B) : const Color(0xFFA2829F),
              ),
            ),
            title: Row(
              children: [
                Flexible(
                  child: Text(
                    customer.name,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (customer.isVip) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: _gold,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text('VIP',
                        style: TextStyle(
                            color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                  ),
                ],
              ],
            ),
            subtitle: Text(
              '${customer.purchaseCount} فاتورة • ${customer.totalSpent.toStringAsFixed(2)} د.ج'
              '${customer.phoneNumber.isNotEmpty ? ' • ${customer.phoneNumber}' : ''}',
              style: const TextStyle(fontSize: 12),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  tooltip: 'حذف الزبون',
                  onPressed: () => _confirmDelete(context, ref, customer),
                ),
                PopupMenuButton<String>(
              onSelected: (value) async {
                final repo = ref.read(customerRepositoryProvider);
                switch (value) {
                  case 'vip':
                    await repo.setVip(customer.id, !customer.isVip);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(customer.isVip
                              ? 'تم تحويل ${customer.name} إلى زبون عادي'
                              : 'تم تحويل ${customer.name} إلى زبون VIP'),
                          backgroundColor: Colors.green,
                        ),
                      );
                    }
                    break;
                  case 'edit':
                    if (context.mounted) {
                      showCustomerEditorDialog(context, ref, customer: customer);
                    }
                    break;
                  case 'delete':
                    if (context.mounted) {
                      await _confirmDelete(context, ref, customer);
                    }
                    break;
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'vip',
                  child: Row(
                    children: [
                      Icon(
                        customer.isVip ? Icons.person_outline : Icons.workspace_premium,
                        size: 18,
                        color: customer.isVip ? Colors.grey : const Color(0xFFB8860B),
                      ),
                      const SizedBox(width: 8),
                      Text(customer.isVip ? 'تحويل إلى زبون عادي' : 'تحويل إلى VIP'),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'edit',
                  child: Row(
                    children: [
                      Icon(Icons.edit, size: 18),
                      SizedBox(width: 8),
                      Text('تعديل البيانات'),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'delete',
                  child: Row(
                    children: [
                      Icon(Icons.delete_outline, size: 18, color: Colors.red),
                      SizedBox(width: 8),
                      Text('حذف', style: TextStyle(color: Colors.red)),
                    ],
                  ),
                ),
                  ],
                ),
              ],
            ),
            onTap: () => context.push('/customers/${customer.id}', extra: customer),
          ),
        );
      },
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    Customer customer,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الزبون'),
        content: Text('هل تريد حذف "${customer.name}" من قائمة الزبائن؟\n'
            'الفواتير القديمة تبقى محفوظة في التقارير.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.delete_forever),
            label: const Text('حذف'),
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await ref.read(customerRepositoryProvider).deleteCustomer(customer.id);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('تم حذف الزبون "${customer.name}" ✓'),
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
}

/// بطاقة إضافة / تعديل زبون مباشرة من خانة الزبائن.
Future<void> showCustomerEditorDialog(
  BuildContext context,
  WidgetRef ref, {
  Customer? customer,
}) async {
  final nameController = TextEditingController(text: customer?.name ?? '');
  final phoneController = TextEditingController(text: customer?.phoneNumber ?? '');
  final notesController = TextEditingController(text: customer?.notes ?? '');
  bool isVip = customer?.isVip ?? false;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDlgState) => AlertDialog(
        title: Text(customer == null ? 'إضافة زبون جديد' : 'تعديل بيانات الزبون'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'اسم الزبون',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'رقم الهاتف (اختياري)',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: notesController,
                decoration: const InputDecoration(
                  labelText: 'ملاحظات (اختياري)',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.notes),
                ),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                value: isVip,
                onChanged: (v) => setDlgState(() => isVip = v),
                activeThumbColor: _gold,
                contentPadding: EdgeInsets.zero,
                title: const Text('زبون VIP', style: TextStyle(fontWeight: FontWeight.bold)),
                secondary: Icon(Icons.workspace_premium,
                    color: isVip ? const Color(0xFFB8860B) : Colors.grey),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () async {
              final name = nameController.text.trim();
              if (name.isEmpty) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(content: Text('الرجاء كتابة اسم الزبون')),
                );
                return;
              }
              final repo = ref.read(customerRepositoryProvider);
              if (customer == null) {
                await repo.createCustomer(Customer(
                  id: const Uuid().v4(),
                  name: name,
                  phoneNumber: phoneController.text.trim(),
                  notes: notesController.text.trim(),
                  isVip: isVip,
                  createdAt: DateTime.now(),
                ));
              } else {
                await repo.updateCustomer(customer.copyWith(
                  name: name,
                  phoneNumber: phoneController.text.trim(),
                  notes: notesController.text.trim(),
                  isVip: isVip,
                ));
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    ),
  );

  nameController.dispose();
  phoneController.dispose();
  notesController.dispose();
}
