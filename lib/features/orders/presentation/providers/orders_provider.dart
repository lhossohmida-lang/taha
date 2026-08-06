import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../inventory/domain/models/product_model.dart';
import '../../../inventory/presentation/providers/inventory_provider.dart';
import '../../data/order_repository.dart';
import '../../domain/models/order_model.dart';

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

/// أسعار الكتالوج الحالية — لكشف اختلاف السعر في الطلبيات القديمة.
final currentPricesProvider = Provider<Map<String, double>>((ref) {
  final products = ref.watch(inventoryProvider).value ?? const <Product>[];
  return {for (final p in products) p.id: p.sellPrice};
});
