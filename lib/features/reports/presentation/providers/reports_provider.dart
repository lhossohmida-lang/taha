import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../sales/domain/models/sale_model.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

// Date range state using Notifier (Riverpod 3.x compatible)
class DateRangeNotifier extends Notifier<DateTime> {
  final DateTime Function() _initialValue;

  DateRangeNotifier(this._initialValue);

  @override
  DateTime build() => _initialValue();

  void setDate(DateTime date) => state = date;
}

final reportStartDateProvider = NotifierProvider<DateRangeNotifier, DateTime>(() {
  return DateRangeNotifier(() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  });
});

final reportEndDateProvider = NotifierProvider<DateRangeNotifier, DateTime>(() {
  return DateRangeNotifier(() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day, 23, 59, 59);
  });
});

// All sales - unfiltered stream (store-scoped)
final salesReportsProvider = StreamProvider<List<Sale>>((ref) {
  final storeId = ref.watch(storeIdProvider);
  if (storeId == null || storeId.isEmpty) return Stream.value([]);

  return FirebaseFirestore.instance
      .collection('stores')
      .doc(storeId)
      .collection('sales')
      .orderBy('timestamp', descending: true)
      .snapshots()
      .map((snapshot) => snapshot.docs.map((doc) => Sale.fromFirestore(doc)).toList());
});

// Filtered sales based on date range
final filteredSalesProvider = Provider<List<Sale>>((ref) {
  final sales = ref.watch(salesReportsProvider).value ?? [];
  final start = ref.watch(reportStartDateProvider);
  final end = ref.watch(reportEndDateProvider);
  return sales.where((sale) =>
      sale.timestamp.isAfter(start.subtract(const Duration(seconds: 1))) &&
      sale.timestamp.isBefore(end.add(const Duration(seconds: 1)))).toList();
});

// Total sales in date range
final filteredSalesTotalProvider = Provider<double>((ref) {
  final sales = ref.watch(filteredSalesProvider);
  return sales.fold(0.0, (sum, sale) => sum + sale.totalAmount);
});

// For compatibility
final todaySalesTotalProvider = Provider<double>((ref) {
  return ref.watch(filteredSalesTotalProvider);
});
