import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../data/employee_repository.dart';
import '../../../auth/domain/models/user_model.dart';
import '../../../auth/data/auth_repository.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../shared/widgets/app_navigation_drawer.dart';
import '../widgets/shift_schedule_picker.dart';
import '../widgets/attendance_board.dart';

class EmployeesScreen extends ConsumerWidget {
  const EmployeesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final employeesAsync = ref.watch(employeesListProvider);

    return DefaultTabController(
      length: 2,
      child: Scaffold(
      drawer: const AppNavigationDrawer(),
      appBar: AppBar(
        title: const Text('إدارة الخدام'),
        actions: [
          IconButton(
            icon: const Icon(Icons.person_add),
            onPressed: () => _showAddEmployeeDialog(context, ref),
            tooltip: 'إضافة عامل',
          )
        ],
        bottom: const TabBar(
          tabs: [
            Tab(icon: Icon(Icons.calendar_month), text: 'الحضور'),
            Tab(icon: Icon(Icons.manage_accounts), text: 'الحسابات'),
          ],
        ),
      ),
      body: TabBarView(children: [
        const AttendanceBoard(),
        employeesAsync.when(
        data: (employees) {
          if (employees.isEmpty) {
            return const Center(child: Text('لا يوجد عمال مسجلين حالياً'));
          }
          return ListView.builder(
            itemCount: employees.length,
            itemBuilder: (context, index) {
              final employee = employees[index];
              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: const Color(0xFF0A84FF),
                  child: Text(employee.name.isNotEmpty ? employee.name[0] : 'ع', style: const TextStyle(color: Colors.white)),
                ),
                title: Text(employee.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${employee.salaryType == 'daily' ? 'راتب يومي' : 'راتب شهري'}: ${employee.salary} د.ج | المتبقي: ${employee.remainingSalary} د.ج'),
                    Text(describeShifts(employee.shifts),
                        style: const TextStyle(fontSize: 11, color: Color(0xFF6A5C8C)),
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
                isThreeLine: true,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      tooltip: 'حذف العامل',
                      onPressed: () => _confirmDeleteEmployee(context, ref, employee),
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
                onTap: () {
                  context.push('/employees/${employee.uid}', extra: employee);
                },
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('حدث خطأ: $error')),
      ),
      ]),
      ),
    );
  }

  void _showAddEmployeeDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) => const _AddEmployeeDialog(),
    );
  }

  Future<void> _confirmDeleteEmployee(
    BuildContext context,
    WidgetRef ref,
    UserModel employee,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red),
            SizedBox(width: 8),
            Expanded(child: Text('حذف العامل', style: TextStyle(color: Colors.red))),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('هل تريد حذف "${employee.name}" نهائياً؟'),
            const SizedBox(height: 12),
            const Text('سيتم حذف ملفه وكل حركاته المالية، ولن يعود قادراً على '
                'الدخول إلى بيانات المحل.',
                style: TextStyle(color: Colors.grey, fontSize: 13)),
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
      await ref.read(employeeRepositoryProvider).deleteEmployee(employee.uid);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('تم حذف "${employee.name}" ✓'),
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

class _AddEmployeeDialog extends ConsumerStatefulWidget {
  const _AddEmployeeDialog();

  @override
  ConsumerState<_AddEmployeeDialog> createState() => _AddEmployeeDialogState();
}

class _AddEmployeeDialogState extends ConsumerState<_AddEmployeeDialog> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nameController = TextEditingController();
  final _salaryController = TextEditingController();
  String _salaryType = 'monthly';
  
  final Map<String, String> _availableScreens = {
    '/sales': 'نقطة البيع',
    '/inventory': 'المخزون',
    '/cashbox': 'لكاس',
    '/orders': 'الطلبات (المتجر الإلكتروني)',
    '/customers': 'الزبائن',
    '/credit': 'الكريديات',
    '/reservations': 'الفارسمون (الحجز)',
    '/reports': 'لاروسات',
  };
  final Set<String> _selectedScreens = {'/sales'};
  Set<String> _shifts = {};
  bool _isLoading = false;

  void _submit() async {
    if (_emailController.text.isEmpty || _passwordController.text.isEmpty || _nameController.text.isEmpty) return;

    // عامل بلا أي قسم لا يستطيع استعمال التطبيق إطلاقاً — نمنع إنشاءه
    // بدل أن يكتشف صاحب المحل ذلك بعد أن يعطي العامل حسابه.
    if (_selectedScreens.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('اختر قسماً واحداً على الأقل للعامل'),
        backgroundColor: Colors.orange,
      ));
      return;
    }
    
    final storeId = ref.read(storeIdProvider);
    if (storeId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('خطأ: لم يتم العثور على معرف المتجر')));
      return;
    }

    setState(() => _isLoading = true);
    try {
      final relinked = await ref.read(authRepositoryProvider).createEmployeeAccount(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
        name: _nameController.text.trim(),
        allowedScreens: _selectedScreens.toList(),
        salary: double.tryParse(_salaryController.text) ?? 0.0,
        salaryType: _salaryType,
        shifts: _shifts.toList()..sort(),
        adminStoreId: storeId,
      );
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(relinked
                ? 'كان للبريد حساب سابق — أُعيد ربطه بالمحل'
                : 'تم إنشاء حساب العامل بنجاح')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('خطأ: $e')));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('إضافة عامل جديد'),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _nameController,
                decoration: const InputDecoration(labelText: 'الاسم'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _emailController,
                decoration: const InputDecoration(labelText: 'البريد الإلكتروني (لتسجيل الدخول)'),
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _passwordController,
                decoration: const InputDecoration(labelText: 'كلمة المرور (6 أحرف على الأقل)'),
                obscureText: true,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _salaryController,
                      decoration: const InputDecoration(labelText: 'الراتب (د.ج)'),
                      keyboardType: TextInputType.number,
                    ),
                  ),
                  const SizedBox(width: 8),
                  DropdownButton<String>(
                    value: _salaryType,
                    items: const [
                      DropdownMenuItem(value: 'daily', child: Text('يومي')),
                      DropdownMenuItem(value: 'monthly', child: Text('شهري')),
                    ],
                    onChanged: (val) {
                      if (val != null) setState(() => _salaryType = val);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ShiftSchedulePicker(
                selected: _shifts,
                onChanged: (v) => setState(() => _shifts = v),
              ),
              const SizedBox(height: 16),
              const Text('الصلاحيات (الشاشات المسموحة):', style: TextStyle(fontWeight: FontWeight.bold)),
              ..._availableScreens.entries.map((e) => CheckboxListTile(
                title: Text(e.value),
                value: _selectedScreens.contains(e.key),
                onChanged: (val) {
                  setState(() {
                    if (val == true) {
                      _selectedScreens.add(e.key);
                    } else {
                      _selectedScreens.remove(e.key);
                    }
                  });
                },
              )).toList(),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        ElevatedButton(
          onPressed: _isLoading ? null : _submit,
          child: _isLoading ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator()) : const Text('إضافة'),
        ),
      ],
    );
  }
}
