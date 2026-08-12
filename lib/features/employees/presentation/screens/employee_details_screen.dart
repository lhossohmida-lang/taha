import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../auth/domain/models/user_model.dart';
import '../../../cashbox/domain/models/cash_transaction_model.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../widgets/employee_sales_tab.dart';

class EmployeeDetailsScreen extends ConsumerWidget {
  final UserModel employee;

  const EmployeeDetailsScreen({super.key, required this.employee});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(employee.name),
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.receipt_long), text: 'مبيعاته'),
              Tab(icon: Icon(Icons.money_off), text: 'سحوباته'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            EmployeeSalesTab(employee: employee),
            _withdrawalsTab(ref),
          ],
        ),
      ),
    );
  }

  Widget _withdrawalsTab(WidgetRef ref) {
    return Padding(
        padding: const EdgeInsets.all(16.0),
        child: StreamBuilder<QuerySnapshot>(
          stream: (() {
              final storeId = ref.read(storeIdProvider) ?? '';
              return FirebaseFirestore.instance
                  .collection('stores')
                  .doc(storeId)
                  .collection('cashbox_transactions')
                  .where('recipientId', isEqualTo: employee.uid)
                  .snapshots();
            })(),
          builder: (context, snapshot) {
            double totalTaken = 0.0;
            List<CashTransaction> transactions = [];

            if (snapshot.hasData) {
              transactions = snapshot.data!.docs
                  .map((doc) => CashTransaction.fromFirestore(doc))
                  .toList();
              
              // Sort locally to avoid Firestore composite index requirement
              transactions.sort((a, b) => b.timestamp.compareTo(a.timestamp));
              
              for (var tx in transactions) {
                totalTaken += tx.amount;
              }
            }

            return Column(
              children: [
                _buildEmployeeInfoCard(ref.context, totalTaken),
                const SizedBox(height: 24),
                const Align(
                  alignment: Alignment.centerRight,
                  child: Text('سجل السحوبات من الصندوق:', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                ),
                const Divider(),
                Expanded(
                  child: snapshot.hasError
                      ? Center(child: Text('خطأ: ${snapshot.error}'))
                      : snapshot.connectionState == ConnectionState.waiting
                          ? const Center(child: CircularProgressIndicator())
                          : transactions.isEmpty
                              ? const Center(child: Text('لا توجد عمليات سحب مسجلة لهذا العامل'))
                              : ListView.builder(
                                  itemCount: transactions.length,
                                  itemBuilder: (context, index) {
                                    final tx = transactions[index];
                                    return ListTile(
                                      leading: const CircleAvatar(
                                        backgroundColor: Colors.orange,
                                        child: Icon(Icons.money_off, color: Colors.white),
                                      ),
                                      title: Text(tx.note.isNotEmpty ? tx.note : 'مصروف / سحب', style: const TextStyle(fontWeight: FontWeight.bold)),
                                      subtitle: Text(tx.timestamp.toString().substring(0, 16)),
                                      trailing: Text('${tx.amount} د.ج', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.red)),
                                    );
                                  },
                                ),
                ),
              ],
            );
          },
        ),
    );
  }

  Widget _buildEmployeeInfoCard(BuildContext context, double totalTaken) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('نوع الراتب:', style: TextStyle(fontSize: 16)),
                Text(employee.salaryType == 'daily' ? 'يومي' : 'شهري', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('قيمة الراتب:', style: TextStyle(fontSize: 16)),
                Text('${employee.salary} د.ج', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.blue)),
              ],
            ),
            const Divider(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('إجمالي ما أخذه:', style: TextStyle(fontSize: 16)),
                Text('$totalTaken د.ج', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.red)),
              ],
            ),
            const Divider(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('الباقي من الراتب:', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                Text('${employee.salary - totalTaken} د.ج', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.green)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
