import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../auth/presentation/providers/auth_provider.dart';
import '../../sales/domain/models/sale_model.dart';
import '../domain/models/customer_model.dart';
import '../../../shared/services/queue_write.dart';

final customerRepositoryProvider = Provider<CustomerRepository>((ref) {
  final storeId = ref.watch(storeIdProvider);
  return CustomerRepository(FirebaseFirestore.instance, storeId: storeId ?? '');
});

class CustomerRepository {
  final FirebaseFirestore _firestore;
  final String storeId;

  CustomerRepository(this._firestore, {required this.storeId});

  DocumentReference get _storeDoc => _firestore.collection('stores').doc(storeId);

  CollectionReference get _customers => _storeDoc.collection('customers');
  CollectionReference get _sales => _storeDoc.collection('sales');

  Stream<List<Customer>> watchCustomers() {
    if (storeId.isEmpty) return Stream.value(const []);
    return _customers.snapshots().map((snapshot) {
      final list = snapshot.docs.map((doc) => Customer.fromFirestore(doc)).toList();
      list.sort((a, b) => a.name.compareTo(b.name));
      return list;
    });
  }

  /// كل فواتير زبون معيّن، مرتّبة من الأحدث إلى الأقدم.
  Stream<List<Sale>> watchCustomerSales(String customerId) {
    if (storeId.isEmpty || customerId.isEmpty) return Stream.value(const []);
    return _sales.where('customerId', isEqualTo: customerId).snapshots().map((snapshot) {
      final list = snapshot.docs.map((doc) => Sale.fromFirestore(doc)).toList();
      list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      return list;
    });
  }

  Future<void> createCustomer(Customer customer) async {
    await _customers.doc(customer.id).set(customer.toMap());
  }

  Future<void> updateCustomer(Customer customer) async {
    await _customers.doc(customer.id).update({
      'name': customer.name,
      'searchName': customer.searchName,
      'phoneNumber': customer.phoneNumber,
      'isVip': customer.isVip,
      'notes': customer.notes,
    });
  }

  /// تحويل زبون عادي إلى VIP أو العكس.
  Future<void> setVip(String customerId, bool isVip) async {
    await _customers.doc(customerId).update({'isVip': isVip});
  }

  Future<void> deleteCustomer(String customerId) async {
    await _customers.doc(customerId).delete();
  }

  /// يرجع الزبون الموجود بنفس الاسم، وإن لم يوجد ينشئ زبوناً جديداً.
  ///
  /// [knownCustomers] تُمرَّر عادةً من الـ stream المفتوح أصلاً لتفادي قراءة
  /// إضافية من الشبكة.
  Future<Customer> ensureCustomer({
    required String name,
    bool isVip = false,
    String phoneNumber = '',
    List<Customer>? knownCustomers,
  }) async {
    final trimmed = name.trim();
    final normalized = Customer.normalizeName(trimmed);

    Customer? existing;
    if (knownCustomers != null) {
      for (final c in knownCustomers) {
        if (c.searchName == normalized) {
          existing = c;
          break;
        }
      }
    }

    if (existing == null) {
      final query = await _customers.where('searchName', isEqualTo: normalized).limit(1).get();
      if (query.docs.isNotEmpty) {
        existing = Customer.fromFirestore(query.docs.first);
      }
    }

    if (existing != null) {
      // ترقية الزبون إلى VIP إذا طُلب ذلك أثناء البيع.
      if (isVip && !existing.isVip) {
        queueWrite(setVip(existing.id, true));
        existing = existing.copyWith(isVip: true);
      }
      return existing;
    }

    final created = Customer(
      id: const Uuid().v4(),
      name: trimmed,
      phoneNumber: phoneNumber,
      isVip: isVip,
      createdAt: DateTime.now(),
    );
    queueWrite(createCustomer(created));
    return created;
  }

  /// تحديث إحصائيات الزبون بعد تسجيل فاتورة باسمه.
  Future<void> registerPurchase({
    required String customerId,
    required double amount,
    DateTime? at,
  }) async {
    if (customerId.isEmpty) return;
    await _customers.doc(customerId).set({
      'totalSpent': FieldValue.increment(amount),
      'purchaseCount': FieldValue.increment(1),
      'lastPurchaseAt': (at ?? DateTime.now()).toIso8601String(),
    }, SetOptions(merge: true));
  }
}
