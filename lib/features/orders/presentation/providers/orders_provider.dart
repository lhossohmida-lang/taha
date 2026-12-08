import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../inventory/domain/models/product_model.dart';
import '../../../inventory/presentation/providers/inventory_provider.dart';
import '../../data/order_repository.dart';
import '../../domain/models/order_model.dart';
import '../../domain/web_prices.dart';

final ordersProvider = StreamProvider<List<StoreOrder>>((ref) {
  return ref.watch(orderRepositoryProvider).watchOrders();
});

final orderByIdProvider = StreamProvider.family<StoreOrder?, String>((ref, id) {
  return ref.watch(orderRepositoryProvider).watchOrder(id);
});

/// عدد الطلبات بانتظار التأكيد — يُعرض كشارة على عنصر القائمة الجانبية.
final pendingOrdersCountProvider = Provider<int>((ref) {
  final orders = ref.watch(ordersProvider).value ?? const <StoreOrder>[];
  return orders.where((o) => o.isPending).length;
});

/// إحصاءات علوية لشاشة الطلبات.
final ordersStatsProvider = Provider<({int today, int pending, double confirmedTotal})>((ref) {
  final orders = ref.watch(ordersProvider).value ?? const <StoreOrder>[];
  final now = DateTime.now();
  final startOfDay = DateTime(now.year, now.month, now.day);

  int today = 0;
  int pending = 0;
  double confirmedTotal = 0;

  for (final o in orders) {
    if (o.createdAt != null && o.createdAt!.isAfter(startOfDay)) today++;
    if (o.isPending) pending++;
    if (!o.isPending && !o.isCancelled && !o.isInquiry) confirmedTotal += o.total;
  }

  return (today: today, pending: pending, confirmedTotal: confirmedTotal);
});

/// أسعار تصاميم الموقع (مستقلّة عن المخزون)، بنفس معرّفات بنود الطلبية.
final webPricesProvider = StreamProvider<Map<String, double>>((ref) {
  final storeId = ref.watch(storeIdProvider);
  if (storeId == null || storeId.isEmpty) return Stream.value(const {});
  return FirebaseFirestore.instance
      .collection('webStore')
      .doc(storeId)
      .collection('looks')
      .snapshots()
      .map((snapshot) => webPrices({
            for (final doc in snapshot.docs) doc.id: doc.data(),
          }));
});

/// الأسعار الحالية — لكشف اختلاف السعر في الطلبيات (الزبونة هي من ترسله).
final currentPricesProvider = Provider<Map<String, double>>((ref) {
  final products = ref.watch(inventoryProvider).value ?? const <Product>[];
  return {
    for (final p in products) p.id: p.sellPrice,
    ...ref.watch(webPricesProvider).value ?? const {},
  };
});
