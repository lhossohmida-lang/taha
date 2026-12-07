import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/models/employee_transaction_model.dart';
import '../../auth/domain/models/user_model.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import 'package:uuid/uuid.dart';

final employeeRepositoryProvider = Provider<EmployeeRepository>((ref) {
  final storeId = ref.watch(storeIdProvider);
  return EmployeeRepository(FirebaseFirestore.instance, storeId: storeId ?? '');
});

// Provides a list of all employees (Admin only)
final employeesListProvider = StreamProvider<List<UserModel>>((ref) {
  return ref.watch(employeeRepositoryProvider).streamEmployees();
});

// Provides a specific employee's transactions
final employeeTransactionsProvider = StreamProvider.family<List<EmployeeTransaction>, String>((ref, employeeId) {
  return ref.watch(employeeRepositoryProvider).streamEmployeeTransactions(employeeId);
});

class EmployeeRepository {
  final FirebaseFirestore _firestore;
  final String storeId;

  EmployeeRepository(this._firestore, {required this.storeId});

  DocumentReference get _storeDoc =>
      _firestore.collection('stores').doc(storeId);

  CollectionReference get _users => _storeDoc.collection('users');
  CollectionReference get _employeeTxs => _storeDoc.collection('employee_transactions');
  CollectionReference get _cashbox => _storeDoc.collection('cashbox_transactions');

  Stream<List<UserModel>> streamEmployees() {
    return _users
        .where('role', isEqualTo: 'employee')
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map((doc) => UserModel.fromMap(doc.data() as Map<String, dynamic>, doc.id)).toList());
  }

  Stream<List<EmployeeTransaction>> streamEmployeeTransactions(String employeeId) {
    return _employeeTxs
        .where('employeeId', isEqualTo: employeeId)
        .orderBy('date', descending: true)
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map((doc) => EmployeeTransaction.fromFirestore(doc)).toList());
  }

  /// حذف عامل من المحل: يُحذف ملفه وكل حركاته المالية المسجّلة باسمه.
  ///
  /// ملاحظة: هذا يمنعه من الدخول إلى بيانات المحل (قواعد Firestore تعتمد
  /// على وجود مستنده تحت المحل)، لكنه لا يحذف حساب تسجيل الدخول نفسه من
  /// Firebase Auth — ذلك يتطلّب صلاحيات إدارية من الخادم.
  Future<void> deleteEmployee(String employeeId) async {
    final txs = await _employeeTxs.where('employeeId', isEqualTo: employeeId).get();

    final batch = _firestore.batch();
    for (final doc in txs.docs) {
      batch.delete(doc.reference);
    }
    batch.delete(_users.doc(employeeId));
    await batch.commit();
  }

  Future<void> updateEmployeeSalaryAndPermissions(String employeeId, double newSalary, String newSalaryType, List<String> allowedScreens) async {
    await _users.doc(employeeId).update({
      'salary': newSalary,
      'salaryType': newSalaryType,
      'allowedScreens': allowedScreens,
    });
  }

  /// حفظ برنامج دوام العامل (فترات الأسبوع).
  Future<void> updateShifts(String employeeId, List<String> shifts) async {
    await _users.doc(employeeId).update({'shifts': shifts});
  }

  /// يصدر باركود بطاقة للعامل: 8 أرقام (تُقرأ بسرعة) تبدأ بـ 99.
  Future<String> issueBadge(String employeeId, Set<String> taken) async {
    final rng = Random();
    String code;
    do {
      code = '99${List.generate(6, (_) => rng.nextInt(10)).join()}';
    } while (taken.contains(code));
    await _users.doc(employeeId).update({
      'badgeCode': code,
      'badgeSince': DateTime.now().toIso8601String(),
    });
    return code;
  }

  Future<void> addTransaction(EmployeeTransaction transaction, {bool updateCashbox = false, String? adminId}) async {
    final batch = _firestore.batch();

    final txRef = _employeeTxs.doc(transaction.id);
    batch.set(txRef, transaction.toMap());

    if (updateCashbox) {
      final cashTxRef = _cashbox.doc(const Uuid().v4());
      batch.set(cashTxRef, {
        'type': 'Expense',
        'amount': transaction.amount,
        'note': 'دفع لعامل: ${transaction.type == 'advance' ? 'تسبيق' : 'راتب'}',
        'timestamp': transaction.date.toIso8601String(),
        'userId': adminId ?? 'admin',
      });
    }

    await batch.commit();
  }
}
