import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/presentation/providers/auth_provider.dart';
import '../../inventory/domain/models/product_model.dart';
import '../domain/models/order_model.dart';

final orderRepositoryProvider = Provider<OrderRepository>((ref) {
  final storeId = ref.watch(storeIdProvider);
  return OrderRepository(FirebaseFirestore.instance, storeId: storeId ?? '');
});

/// خطأ يحمل رسالة عربية جاهزة للعرض.
class OrderException implements Exception {
  final String message;
  const OrderException(this.message);
  @override
  String toString() => message;
}

class OrderRepository {
  final FirebaseFirestore _firestore;
  final String storeId;

  OrderRepository(this._firestore, {required this.storeId});

  CollectionReference get _orders =>
      _firestore.collection('publicOrders').doc(storeId).collection('orders');

  CollectionReference get _products =>
      _firestore.collection('stores').doc(storeId).collection('products');

  /// مخزون ألوان موديلات المتجر الحيّ، تُنقصه الطلبيات وتُرجعه الإلغاءات.
  CollectionReference get _webStock =>
      _firestore.collection('webStore').doc(storeId).collection('stock');

  CollectionReference get _publicProducts =>
      _firestore.collection('publicCatalog').doc(storeId).collection('products');

  Stream<List<StoreOrder>> watchOrders() {
    if (storeId.isEmpty) return Stream.value(const []);
    return _orders.snapshots().map((snapshot) {
      final list = snapshot.docs.map((doc) => StoreOrder.fromFirestore(doc)).toList();
      // الترتيب محلياً: createdAt قد يكون serverTimestamp غير محسوم لحظة الكتابة.
      list.sort((a, b) {
        final ad = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bd = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bd.compareTo(ad);
      });
      return list;
    });
  }

  Stream<StoreOrder?> watchOrder(String orderId) {
    if (storeId.isEmpty) return Stream.value(null);
    return _orders
        .doc(orderId)
        .snapshots()
        .map((doc) => doc.exists ? StoreOrder.fromFirestore(doc) : null);
  }

  /// يغيّر حالة الطلبية ويعدّل المخزون تبعاً لذلك، كله داخل transaction واحدة
  /// حتى لا يحدث بيع زائد عند عمل جهازين في نفس اللحظة.
  ///
  /// - `confirmed` → حجز الكمية (reserved += qty)
  /// - `shipped`   → خصم فعلي (quantity -= qty, reserved -= qty)
  /// - `cancelled` → إرجاع المحجوز
  Future<void> updateStatus({
    required StoreOrder order,
    required String newStatus,
    required String byUserName,
  }) async {
    if (order.status == newStatus) return;

    final orderRef = _orders.doc(order.id);

    // نحدّد أثر الانتقال على المخزون.
    final wasReserved = _reservesStock(order.status);
    final willReserve = _reservesStock(newStatus);
    final wasDeducted = _deductsStock(order.status);
    final willDeduct = _deductsStock(newStatus);

    final needsStockWork = !order.isInquiry &&
        (wasReserved != willReserve || wasDeducted != willDeduct);

    final touched = <String, int>{}; // productId → الكمية النهائية بعد التعديل

    // إلغاء طلبية متجر أُنقص مخزونها: تُرجَع قطعها إلى ألوانها (مرة واحدة).
    final restore = newStatus == OrderStatus.cancelled && order.restoresWebStock;

    await _firestore.runTransaction((tx) async {
      // ── كل القراءات أولاً (شرط Firestore) ──
      final Map<String, DocumentSnapshot> snapshots = {};
      if (needsStockWork) {
        for (final item in order.items) {
          if (item.productId.isEmpty) continue;
          if (snapshots.containsKey(item.productId)) continue;
          snapshots[item.productId] = await tx.get(_products.doc(item.productId));
        }
      }

      final Map<String, DocumentSnapshot> webStock = {};
      if (restore) {
        for (final id in order.webStockCandidates) {
          webStock[id] = await tx.get(_webStock.doc(id));
        }
      }

      // ── ثم الكتابات ──
      final back = restore
          ? order.webStockReturns((id) => webStock[id]?.exists ?? false)
          : const <String, int>{};
      for (final entry in back.entries) {
        final snap = webStock[entry.key]!;
        final left = ((snap.data() as Map<String, dynamic>)['remaining'] as num?)?.toInt() ?? 0;
        tx.update(snap.reference, {'remaining': left + entry.value});
      }

      if (needsStockWork) {
        // نجمّع الكميات لكل منتج (قد يتكرّر بمقاسات مختلفة).
        final quantities = <String, int>{};
        for (final item in order.items) {
          if (item.productId.isEmpty) continue;
          quantities[item.productId] = (quantities[item.productId] ?? 0) + item.qty;
        }

        for (final entry in quantities.entries) {
          final snap = snapshots[entry.key];
          if (snap == null || !snap.exists) continue; // منتج محذوف: نتجاوزه

          final product = Product.fromFirestore(snap);
          int quantity = product.quantity;
          int reserved = product.reserved;

          // نفكّ أثر الحالة القديمة
          if (wasReserved) reserved -= entry.value;
          if (wasDeducted) quantity += entry.value;

          // ثم نطبّق أثر الحالة الجديدة
          if (willReserve) reserved += entry.value;
          if (willDeduct) quantity -= entry.value;

          if (reserved < 0) reserved = 0;

          if (quantity < 0) {
            throw OrderException(
              'الكمية غير كافية للمنتج «${product.name}» — المتوفّر ${product.quantity}',
            );
          }
          if (willReserve && reserved > quantity) {
            throw OrderException(
              'الكمية غير كافية لحجز «${product.name}» — المتوفّر ${product.quantity} '
              'والمحجوز سيصبح $reserved',
            );
          }

          tx.update(snap.reference, {'quantity': quantity, 'reserved': reserved});
          touched[entry.key] = quantity - reserved;
        }
      }

      tx.update(orderRef, {
        'status': newStatus,
        'updatedAt': FieldValue.serverTimestamp(),
        if (restore) 'stockRestored': true,
        'statusHistory': FieldValue.arrayUnion([
          {
            'status': newStatus,
            'at': DateTime.now().toIso8601String(),
            'by': byUserName,
          }
        ]),
      });
    });

    // تحديث المرآة العامة خارج الـtransaction (لا يجوز خلط المجموعات فيها).
    for (final entry in touched.entries) {
      try {
        await _publicProducts.doc(entry.key).update({
          'inStock': entry.value > 0,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      } catch (_) {
        // المنتج غير معروض في المتجر — لا مشكلة.
      }
    }
  }

  static bool _reservesStock(String status) =>
      status == OrderStatus.confirmed || status == OrderStatus.preparing;

  static bool _deductsStock(String status) =>
      status == OrderStatus.shipped || status == OrderStatus.delivered;

  Future<void> updateDeposit({
    required String orderId,
    required bool paid,
    required double amount,
    required String method,
  }) async {
    await _orders.doc(orderId).update({
      'deposit': {
        'required': amount,
        'status': paid ? 'paid' : 'unpaid',
        'method': method,
        if (paid) 'paidAt': FieldValue.serverTimestamp(),
      },
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> setDeliveryFee({required StoreOrder order, required double fee}) async {
    await _orders.doc(order.id).update({
      'deliveryFee': fee,
      'total': order.subtotal + fee,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteOrder(String orderId) async {
    await _orders.doc(orderId).delete();
  }
}
