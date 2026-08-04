import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/models/cash_transaction_model.dart';
import '../../data/cashbox_repository.dart';

final cashTransactionsProvider = StreamProvider<List<CashTransaction>>((ref) {
  final repository = ref.watch(cashboxRepositoryProvider);
  return repository.watchTransactions();
});

final cashboxBalanceProvider = Provider<double>((ref) {
  final transactions = ref.watch(cashTransactionsProvider).value ?? [];
  double balance = 0;
  for (var tx in transactions) {
    if (tx.type == 'Income' || tx.type == 'Initial') {
      balance += tx.amount;
    } else {
      balance -= tx.amount;
    }
  }
  return balance;
});
