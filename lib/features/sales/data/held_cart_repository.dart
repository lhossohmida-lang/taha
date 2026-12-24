import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../auth/presentation/providers/auth_provider.dart';
import '../../inventory/data/stock_moves.dart';
import '../domain/models/sale_model.dart';
import '../../../shared/services/queue_write.dart';

/// سلّة معلّقة: زبونة اختارت منتجاتها وتركتها عندنا لتعود لاحقاً.
class HeldCart {
  final String id;
  final String customerName;
  final List<SaleItem> items;
  final double discount;
  final DateTime createdAt;
  final String note;

  /// خرجت بضاعتها من المخزون عند التعليق (السلال القديمة: false).
  final bool stockTaken;

  const HeldCart({
    required this.id,
    required this.customerName,
    required this.items,
    this.discount = 0,
    required this.createdAt,
    this.note = '',
    this.stockTaken = false,
  });

  double get total =>
      items.fold(0.0, (sum, i) => sum + i.total) - discount;

  int get itemCount => items.fold(0, (sum, i) => sum + i.quantity);

  Map<String, dynamic> toMap() => {
        'customerName': customerName,
        'items': items.map((i) => i.toMap()).toList(),
        'discount': discount,
        'createdAt': createdAt.toIso8601String(),
        'note': note,
        'stockTaken': stockTaken,
      };

  factory HeldCart.fromFirestore(DocumentSnapshot doc) {
    final map = doc.data() as Map<String, dynamic>? ?? {};
    return HeldCart(
      id: doc.id,
      customerName: map['customerName'] ?? '',
      items: (map['items'] as List? ?? [])
          .whereType<Map>()
          .map((e) => SaleItem.fromMap(Map<String, dynamic>.from(e)))
          .toList(),
      discount: (map['discount'] ?? 0).toDouble(),
      createdAt: map['createdAt'] != null
          ? DateTime.tryParse(map['createdAt']) ?? DateTime.now()
          : DateTime.now(),
      note: map['note'] ?? '',
      stockTaken: map['stockTaken'] == true,
    );
  }
}

final heldCartRepositoryProvider = Provider<HeldCartRepository>((ref) {
  final storeId = ref.watch(storeIdProvider);
  return HeldCartRepository(FirebaseFirestore.instance, storeId: storeId ?? '');
});

class HeldCartRepository {
  final FirebaseFirestore _firestore;
  final String storeId;

  HeldCartRepository(this._firestore, {required this.storeId});

  CollectionReference get _held =>
      _firestore.collection('stores').doc(storeId).collection('held_carts');
  CollectionReference get _products =>
      _firestore.collection('stores').doc(storeId).collection('products');

  Stream<List<HeldCart>> watch() {
    if (storeId.isEmpty) return Stream.value(const []);
    return _held.snapshots().map((snap) {
      final list = snap.docs.map(HeldCart.fromFirestore).toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  /// يعلّق السلة ويُخرج بضاعتها من المخزون. يرمي إن لم تكفِ الكمية.
  Future<void> hold({
    required String customerName,
    required List<SaleItem> items,
    double discount = 0,
    String note = '',
  }) async {
    final stock = await resolveStock(_products, items, mustHave: true);
    final cart = HeldCart(
      id: const Uuid().v4(),
      customerName: customerName.trim(),
      items: items,
      discount: discount,
      createdAt: DateTime.now(),
      note: note.trim(),
      stockTaken: true,
    );
    final batch = _firestore.batch();
    batch.set(_held.doc(cart.id), cart.toMap());
    for (final e in stock.entries) {
      batch.update(e.key, {'quantity': FieldValue.increment(-e.value)});
    }
    queueWrite(batch.commit());
  }

  /// يُخرج بضاعة سلة قديمة (عُلّقت قبل هذا النظام) من المخزون.
  Future<void> takeStock(HeldCart cart) async {
    if (cart.stockTaken) return;
    final stock = await resolveStock(_products, cart.items, mustHave: true);
    await _firestore.runTransaction((tx) async {
      final ref = _held.doc(cart.id);
      final snap = await tx.get(ref);
      if (!snap.exists || HeldCart.fromFirestore(snap).stockTaken) return;
      for (final e in stock.entries) {
        tx.update(e.key, {'quantity': FieldValue.increment(-e.value)});
      }
      tx.update(ref, {'stockTaken': true});
    });
  }

  /// يزيل السلة المعلّقة وتعود بضاعتها إلى المخزون (حذف أو استعادة).
  Future<void> remove(HeldCart cart) async {
    final ref = _held.doc(cart.id);
    if (!cart.stockTaken) return queueWrite(ref.delete());
    final stock = await resolveStock(_products, cart.items, mustHave: false);
    final batch = _firestore.batch();
    // التعديل يفشل إن حذفها جهاز آخر، فتفشل الدفعة كلها ولا تعود
    // البضاعة إلى المخزون مرّتين.
    batch.update(ref, {'stockTaken': false});
    for (final e in stock.entries) {
      batch.update(e.key, {'quantity': FieldValue.increment(e.value)});
    }
    batch.delete(ref);
    queueWrite(batch.commit());
  }
}

final heldCartsProvider = StreamProvider<List<HeldCart>>((ref) {
  return ref.watch(heldCartRepositoryProvider).watch();
});

final heldCartsCountProvider = Provider<int>((ref) {
  return (ref.watch(heldCartsProvider).value ?? const <HeldCart>[]).length;
});
