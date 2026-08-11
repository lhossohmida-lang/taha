import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../domain/models/expense_account_model.dart';
import '../../../cashbox/domain/models/cash_transaction_model.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

class ExpenseDetailsScreen extends ConsumerWidget {
  final ExpenseAccount account;

  const ExpenseDetailsScreen({super.key, required this.account});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: Text(account.name),
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(24.0),
            color: Theme.of(context).colorScheme.primaryContainer,
            width: double.infinity,
            child: Column(
              children: [
                const Text('إجمالي المصروفات', style: TextStyle(fontSize: 18)),
                const SizedBox(height: 8),
                Text(
                  '${account.totalExpenses.toStringAsFixed(2)} د.ج',
                  style: const TextStyle(fontSize: 36, fontWeight: FontWeight.bold, color: Colors.red),
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: (() {
                final storeId = ref.read(storeIdProvider) ?? '';
                return FirebaseFirestore.instance
                    .collection('stores')
                    .doc(storeId)
                    .collection('cashbox_transactions')
                    // بلا orderBy عمداً: الجمع بين where على حقل و orderBy
                    // على حقل آخر يتطلّب فهرساً مركّباً في Firestore، وبدونه
                    // يفشل الاستعلام برسالة خطأ. نرتّب محلياً بدل ذلك.
                    .where('recipientId', isEqualTo: account.id)
                    .snapshots();
              })(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(child: Text('خطأ: ${snapshot.error}'));
                }
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                final docs = [...(snapshot.data?.docs ?? [])]..sort((a, b) {
                  final ad = (a.data() as Map<String, dynamic>)['timestamp'];
                  final bd = (b.data() as Map<String, dynamic>)['timestamp'];
                  return (bd is String ? bd : '').compareTo(ad is String ? ad : '');
                });
                if (docs.isEmpty) {
                  return const Center(child: Text('لا توجد مصاريف مسجلة لهذا الحساب'));
                }

                return ListView.builder(
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final tx = CashTransaction.fromFirestore(docs[index]);
                    return ListTile(
                      leading: const Icon(Icons.money_off, color: Colors.red),
                      title: Text(tx.note.isNotEmpty ? tx.note : 'مصروف'),
                      subtitle: Text(tx.timestamp.toString().substring(0, 16)),
                      trailing: Text(
                        '- ${tx.amount.toStringAsFixed(2)} د.ج',
                        style: const TextStyle(
                          color: Colors.red,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
