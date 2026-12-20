import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/models/credit_account_model.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import 'package:uuid/uuid.dart';

final creditRepositoryProvider = Provider<CreditRepository>((ref) {
  final storeId = ref.watch(storeIdProvider);
  return CreditRepository(FirebaseFirestore.instance, storeId: storeId ?? '');
});

class CreditRepository {
  final FirebaseFirestore _firestore;
  final String storeId;

  CreditRepository(this._firestore, {required this.storeId});

  DocumentReference get _storeDoc =>
      _firestore.collection('stores').doc(storeId);

  CollectionReference get _creditAccounts => _storeDoc.collection('credit_accounts');
  CollectionReference get _creditPayments => _storeDoc.collection('credit_payments');
  CollectionReference get _cashbox => _storeDoc.collection('cashbox_transactions');

  Stream<List<CreditAccount>> watchAccounts() {
    return _creditAccounts
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs.map((doc) => CreditAccount.fromFirestore(doc)).toList());
  }

  Stream<List<CreditPayment>> watchPayments(String accountId) {
    return _creditPayments
        .where('accountId', isEqualTo: accountId)
        .orderBy('timestamp', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs.map((doc) => CreditPayment.fromFirestore(doc)).toList());
  }

  Future<void> createAccount(CreditAccount account) async {
    await _creditAccounts.doc(account.id).set(account.toMap());
  }

  Future<void> addPayment(CreditPayment payment) async {
    // 1. Fetch current account outside of batch (Flutter web compatibility)
    final accountRef = _creditAccounts.doc(payment.accountId);
    final accountDoc = await accountRef.get();
    
    if (!accountDoc.exists) {
      throw Exception('حساب الكريدي غير موجود');
    }

    final batch = _firestore.batch();

    // 2. Add the payment record
    final paymentRef = _creditPayments.doc(payment.id);
    batch.set(paymentRef, payment.toMap());

    // 3. Update the account's paid amount
    batch.update(accountRef, {
      'paidAmount': FieldValue.increment(payment.amountPaid),
      // تذكيرات الدين المتأخّر تبدأ العدّ من آخر دفعة.
      'lastPaymentAt': payment.timestamp.toIso8601String(),
    });

    // 4. Add to cashbox since it's a payment received
    final cashTxRef = _cashbox.doc(const Uuid().v4());
    batch.set(cashTxRef, {
      'type': 'Income',
      'amount': payment.amountPaid,
      'note': 'دفعة من حساب كريدي: ${payment.note}',
      'timestamp': payment.timestamp.toIso8601String(),
      'userId': payment.cashierId,
      'creditAccountId': payment.accountId,
    });

    await batch.commit();
  }

  /// رقم هاتف صاحب الحساب (لرسائل الدين).
  Future<void> updatePhone(String accountId, String phone) async {
    await _creditAccounts.doc(accountId).update({'phoneNumber': phone.trim()});
  }

  Future<void> deleteAccount(String accountId) async {
    await _creditAccounts.doc(accountId).delete();
  }
}
