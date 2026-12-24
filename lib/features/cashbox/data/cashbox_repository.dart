import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/models/cash_transaction_model.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import 'package:uuid/uuid.dart';

final cashboxRepositoryProvider = Provider<CashboxRepository>((ref) {
  final storeId = ref.watch(storeIdProvider);
  return CashboxRepository(FirebaseFirestore.instance, storeId: storeId ?? '');
});

class CashboxRepository {
  final FirebaseFirestore _firestore;
  final String storeId;

  CashboxRepository(this._firestore, {required this.storeId});

  CollectionReference get _cashbox =>
      _firestore.collection('stores').doc(storeId).collection('cashbox_transactions');

  CollectionReference get _expenseAccounts =>
      _firestore.collection('stores').doc(storeId).collection('expense_accounts');

  CollectionReference get _users =>
      _firestore.collection('stores').doc(storeId).collection('users');

  Stream<List<CashTransaction>> watchTransactions() {
    return _cashbox
        .orderBy('timestamp', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs.map((doc) => CashTransaction.fromFirestore(doc)).toList());
  }

  Future<void> addTransaction(CashTransaction transaction) async {
    final batch = _firestore.batch();
    
    // Add the transaction itself
    final txRef = _cashbox.doc(transaction.id);
    batch.set(txRef, transaction.toMap());

    // Update balances if this is an expense directed to a specific recipient
    if (transaction.type == 'Expense' && transaction.recipientId != null) {
      if (transaction.recipientType == 'expense_account') {
        final accountRef = _expenseAccounts.doc(transaction.recipientId);
        batch.update(accountRef, {
          'totalExpenses': FieldValue.increment(transaction.amount)
        });
      } else if (transaction.recipientType == 'employee') {
        // Here we could deduct from salary or update an 'advances' field.
        // Assuming we add it to a 'withdrawnAmount' field in users collection,
        // or just subtract from 'salary' if that's the logic. For now, we will
        // increment 'withdrawnAmount' so we don't mess up base salary.
        final employeeRef = _users.doc(transaction.recipientId);
        batch.update(employeeRef, {
          'withdrawnAmount': FieldValue.increment(transaction.amount)
        });
      }
    }

    await batch.commit();
  }

  /// حذف حركة نقدية واحدة، مع التراجع عن أثرها على رصيد المستفيد
  /// (عامل أو حساب مصروف) إن وُجد.
  Future<void> deleteTransaction(String transactionId) async {
    final txRef = _cashbox.doc(transactionId);
    final doc = await txRef.get();
    if (!doc.exists) return;

    final tx = CashTransaction.fromFirestore(doc);

    final batch = _firestore.batch();
    batch.delete(txRef);

    if (tx.type == 'Expense' && tx.recipientId != null) {
      if (tx.recipientType == 'expense_account') {
        batch.update(_expenseAccounts.doc(tx.recipientId), {
          'totalExpenses': FieldValue.increment(-tx.amount),
        });
      } else if (tx.recipientType == 'employee') {
        batch.update(_users.doc(tx.recipientId), {
          'withdrawnAmount': FieldValue.increment(-tx.amount),
        });
      }
    }

    // دفعة فارسمون لم يُسلَّم بعد: تُنقص من المدفوع أيضاً.
    final raw = doc.data() as Map<String, dynamic>? ?? {};
    final reservationId = raw['reservationId'] as String? ?? '';
    if (reservationId.isNotEmpty) {
      final resRef = _firestore
          .collection('stores')
          .doc(storeId)
          .collection('reservations')
          .doc(reservationId);
      final res = (await resRef.get()).data();
      if (res != null && res['status'] == 'active') {
        batch.update(resRef, {
          'paidAmount': FieldValue.increment(-tx.amount),
          'capitalPaid':
              FieldValue.increment(-(raw['costPart'] as num? ?? 0).toDouble()),
          'payments': [
            for (final p in res['payments'] as List? ?? const [])
              if (p is Map && p['id'] != transactionId) p,
          ],
        });
      }
    }

    await batch.commit();
  }

  /// Deletes all cashbox transactions older than [beforeDate].
  /// Uses batched deletes (max 500 per batch).
  Future<int> deleteOldTransactions(DateTime beforeDate) async {
    final snapshot = await _cashbox
        .where('timestamp', isLessThan: beforeDate.toIso8601String())
        .get();
    if (snapshot.docs.isEmpty) return 0;

    int deleted = 0;
    const batchSize = 400;
    for (int i = 0; i < snapshot.docs.length; i += batchSize) {
      final batch = _firestore.batch();
      final chunk = snapshot.docs.skip(i).take(batchSize);
      for (final doc in chunk) {
        batch.delete(doc.reference);
      }
      await batch.commit();
      deleted += chunk.length;
    }
    return deleted;
  }
}
