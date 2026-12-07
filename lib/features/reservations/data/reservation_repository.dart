import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/models/reservation_model.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import 'package:uuid/uuid.dart';

final reservationRepositoryProvider = Provider<ReservationRepository>((ref) {
  final storeId = ref.watch(storeIdProvider);
  return ReservationRepository(FirebaseFirestore.instance, storeId: storeId ?? '');
});

class ReservationRepository {
  final FirebaseFirestore _firestore;
  final String storeId;

  ReservationRepository(this._firestore, {required this.storeId});

  DocumentReference get _storeDoc =>
      _firestore.collection('stores').doc(storeId);

  CollectionReference get _reservations => _storeDoc.collection('reservations');
  CollectionReference get _products => _storeDoc.collection('products');
  CollectionReference get _cashbox => _storeDoc.collection('cashbox_transactions');
  CollectionReference get _sales => _storeDoc.collection('sales');

  Stream<List<Reservation>> watchReservations() {
    return _reservations
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs.map((doc) => Reservation.fromFirestore(doc)).toList());
  }

  Future<void> createReservation(Reservation reservation) async {
    final batch = _firestore.batch();
    
    // 1. Add reservation record
    final resRef = _reservations.doc(reservation.id);
    batch.set(resRef, reservation.toMap());

    // 2. Add deposit to cashbox
    if (reservation.depositAmount > 0) {
      final cashTxRef = _cashbox.doc(const Uuid().v4());
      batch.set(cashTxRef, {
        'type': 'Income',
        'amount': reservation.depositAmount,
        'note': 'عربون فارسمون: ${reservation.customerName}',
        'timestamp': reservation.createdAt.toIso8601String(),
        'userId': 'current_user',
      });
    }

    await batch.commit();
  }

  Future<void> completeReservation(Reservation reservation) async {
    // 1. Check products inventory first (outside batch for web support)
    final productDocs = <String, DocumentSnapshot>{};
    for (var item in reservation.items) {
      final productRef = _products.doc(item.product.id);
      final productDoc = await productRef.get();
      if (!productDoc.exists) {
        throw Exception('المنتج غير موجود: ${item.product.name}');
      }
      productDocs[item.product.id] = productDoc;
      
      final currentQty = (productDoc.data() as Map<String, dynamic>)['quantity'] ?? 0;
      if (currentQty < item.quantity) {
        throw Exception('الكمية غير كافية للمنتج: ${item.product.name}');
      }
    }

    final batch = _firestore.batch();

    // 2. Update reservation status
    final resRef = _reservations.doc(reservation.id);
    batch.update(resRef, {'status': 'completed'});

    // 3. خصم ذرّي بمجموع أسطر كل منتج.
    final wanted = <String, int>{};
    for (var item in reservation.items) {
      wanted[item.product.id] = (wanted[item.product.id] ?? 0) + item.quantity;
    }
    for (final entry in wanted.entries) {
      batch.update(_products.doc(entry.key),
          {'quantity': FieldValue.increment(-entry.value)});
    }

    // 4. Add remaining amount to cashbox
    if (reservation.remainingAmount > 0) {
      final cashTxRef = _cashbox.doc(const Uuid().v4());
      batch.set(cashTxRef, {
        'type': 'Income',
        'amount': reservation.remainingAmount,
        'note': 'إكمال دفع فارسمون: ${reservation.customerName}',
        'timestamp': DateTime.now().toIso8601String(),
        'userId': 'current_user',
      });
    }

    // 5. Create a Sale document so it shows in Sales History (لاروسات)
    final saleRef = _sales.doc(reservation.id);
    batch.set(saleRef, {
      'items': reservation.items.map((x) => x.toMap()).toList(),
      'totalAmount': reservation.totalAmount,
      'discount': 0.0,
      'tax': 0.0,
      'paymentMethod': 'فارسمون',
      'timestamp': DateTime.now().toIso8601String(),
      'cashierId': 'current_user',
      'customerId': reservation.customerId,
      'customerName': reservation.customerName,
      'customerIsVip': reservation.customerIsVip,
    });

    await batch.commit();
  }

  Future<void> deleteReservation(String id) async {
    await _reservations.doc(id).delete();
  }

  Future<void> cancelReservation(String id) async {
    await _reservations.doc(id).update({'status': 'cancelled'});
  }
}
