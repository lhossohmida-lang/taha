import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/models/expense_account_model.dart';
import '../../auth/presentation/providers/auth_provider.dart';

final expenseRepositoryProvider = Provider<ExpenseRepository>((ref) {
  final storeId = ref.watch(storeIdProvider);
  return ExpenseRepository(FirebaseFirestore.instance, storeId: storeId ?? '');
});

class ExpenseRepository {
  final FirebaseFirestore _firestore;
  final String storeId;

  ExpenseRepository(this._firestore, {required this.storeId});

  CollectionReference get _expenses =>
      _firestore.collection('stores').doc(storeId).collection('expense_accounts');

  Stream<List<ExpenseAccount>> watchExpenseAccounts() {
    return _expenses.orderBy('createdAt', descending: true).snapshots().map((snapshot) {
      return snapshot.docs.map((doc) => ExpenseAccount.fromFirestore(doc)).toList();
    });
  }

  Future<void> addExpenseAccount(ExpenseAccount account) async {
    await _expenses.doc(account.id).set(account.toMap());
  }

  Future<void> updateExpenseAccount(ExpenseAccount account) async {
    await _expenses.doc(account.id).update(account.toMap());
  }

  Future<void> deleteExpenseAccount(String id) async {
    await _expenses.doc(id).delete();
  }
}
