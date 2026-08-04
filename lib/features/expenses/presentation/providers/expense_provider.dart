import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/models/expense_account_model.dart';
import '../../data/expense_repository.dart';

final expenseAccountsProvider = StreamProvider<List<ExpenseAccount>>((ref) {
  final repository = ref.watch(expenseRepositoryProvider);
  return repository.watchExpenseAccounts();
});
