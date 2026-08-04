import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../sales/domain/models/sale_model.dart';
import '../../data/customer_repository.dart';
import '../../domain/models/customer_model.dart';

/// كل زبائن المحل (عاديين + VIP).
final customersProvider = StreamProvider<List<Customer>>((ref) {
  return ref.watch(customerRepositoryProvider).watchCustomers();
});

/// الزبائن العاديون فقط.
final regularCustomersProvider = Provider<List<Customer>>((ref) {
  final all = ref.watch(customersProvider).value ?? const <Customer>[];
  return all.where((c) => !c.isVip).toList();
});

/// زبائن VIP فقط.
final vipCustomersProvider = Provider<List<Customer>>((ref) {
  final all = ref.watch(customersProvider).value ?? const <Customer>[];
  return all.where((c) => c.isVip).toList();
});

/// فواتير زبون معيّن.
final customerSalesProvider =
    StreamProvider.family<List<Sale>, String>((ref, customerId) {
  return ref.watch(customerRepositoryProvider).watchCustomerSales(customerId);
});
