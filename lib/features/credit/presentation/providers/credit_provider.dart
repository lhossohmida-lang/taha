import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/models/credit_account_model.dart';
import '../../data/credit_repository.dart';

final creditAccountsProvider = StreamProvider<List<CreditAccount>>((ref) {
  final repository = ref.watch(creditRepositoryProvider);
  return repository.watchAccounts();
});

final creditPaymentsProvider = StreamProvider.family<List<CreditPayment>, String>((ref, accountId) {
  final repository = ref.watch(creditRepositoryProvider);
  return repository.watchPayments(accountId);
});
