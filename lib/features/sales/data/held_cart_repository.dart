import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../auth/presentation/providers/auth_provider.dart';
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

  const HeldCart({
    required this.id,
    required this.customerName,
    required this.items,
    this.discount = 0,
    required this.createdAt,
    this.note = '',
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

  Stream<List<HeldCart>> watch() {
    if (storeId.isEmpty) return Stream.value(const []);
    return _held.snapshots().map((snap) {
      final list = snap.docs.map(HeldCart.fromFirestore).toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  Future<void> hold({
    required String customerName,
    required List<SaleItem> items,
    double discount = 0,
    String note = '',
  }) async {
    final cart = HeldCart(
      id: const Uuid().v4(),
      customerName: customerName.trim(),
      items: items,
      discount: discount,
      createdAt: DateTime.now(),
      note: note.trim(),
    );
    queueWrite(_held.doc(cart.id).set(cart.toMap()));
  }

  Future<void> remove(String id) async => queueWrite(_held.doc(id).delete());
}

final heldCartsProvider = StreamProvider<List<HeldCart>>((ref) {
  return ref.watch(heldCartRepositoryProvider).watch();
});

final heldCartsCountProvider = Provider<int>((ref) {
  return (ref.watch(heldCartsProvider).value ?? const <HeldCart>[]).length;
});
