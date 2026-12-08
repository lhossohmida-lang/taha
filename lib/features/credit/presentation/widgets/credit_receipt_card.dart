import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../shared/services/receipt_lookup.dart';
import '../../../../shared/utils/receipt_service.dart';
import '../../../reports/presentation/screens/product_history_screen.dart';
import '../../../sales/domain/models/sale_model.dart';
import '../../domain/models/credit_account_model.dart';
import '../providers/credit_provider.dart';

/// حساب صاحب فاتورة الكريدي: بمعرّفه، وإلّا باسمه (فواتير قديمة).
CreditAccount? accountOfSale(Sale sale, List<CreditAccount> accounts) {
  for (final a in accounts) {
    if (a.id == sale.creditAccountId) return a;
  }
  final name = sale.customerName?.trim().toLowerCase() ?? '';
  if (name.isEmpty) return null;
  for (final a in accounts) {
    if (a.customerName.trim().toLowerCase() == name) return a;
  }
  return null;
}

/// منتجات وصل الكريدي الممسوح مع صاحبها وحسابه.
class CreditReceiptCard extends ConsumerWidget {
  const CreditReceiptCard({
    super.key,
    required this.saleId,
    required this.onOpenAccount,
    required this.onClose,
  });

  final String saleId;
  final void Function(CreditAccount account) onOpenAccount;
  final VoidCallback onClose;

  static final _date = DateFormat('yyyy-MM-dd HH:mm');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sale = ref.watch(saleByIdProvider(saleId));
    final accounts =
        ref.watch(creditAccountsProvider).value ?? const <CreditAccount>[];

    return Card(
      margin: const EdgeInsets.all(12),
      color: const Color(0xFFFFFAEB),
      child: sale.when(
        data: (s) => s == null
            ? ListTile(
                title: const Text('لم تعد هذه الفاتورة موجودة'),
                trailing: IconButton(
                    icon: const Icon(Icons.close), onPressed: onClose),
              )
            : _body(context, s, accountOfSale(s, accounts)),
        loading: () => const Padding(
          padding: EdgeInsets.all(24),
          child: Center(heightFactor: 1, child: CircularProgressIndicator()),
        ),
        error: (e, _) => Padding(
          padding: const EdgeInsets.all(16),
          child: Text('خطأ: $e'),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, Sale sale, CreditAccount? account) {
    String money(double v) => '${v.toStringAsFixed(2)} د.ج';
    final owner = account?.customerName ?? sale.customerName ?? '';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.qr_code_2),
              const SizedBox(width: 8),
              Expanded(
                child: Text(owner,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold)),
              ),
              IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: 'إغلاق',
                  onPressed: onClose),
            ],
          ),
          Text(
            'فاتورة ${ReceiptService.invoiceNumber(sale)} • '
            '${_date.format(sale.timestamp)}',
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const Divider(),
          for (final item in sale.items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Expanded(child: Text(item.product.name)),
                  Text('${item.quantity} × ${item.unitPrice.toStringAsFixed(0)}'),
                  const SizedBox(width: 12),
                  Text(money(item.total),
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          const Divider(),
          Text('إجمالي الفاتورة: ${money(sale.totalAmount)}',
              style: const TextStyle(fontWeight: FontWeight.bold)),
          if (account != null)
            Text(
              'الباقي في حسابه كله: ${money(account.remainingAmount)}',
              style: const TextStyle(
                  fontWeight: FontWeight.bold, color: Colors.red),
            ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (account != null)
                FilledButton.icon(
                  icon: const Icon(Icons.account_balance_wallet_outlined),
                  label: const Text('فتح الحساب'),
                  onPressed: () => onOpenAccount(account),
                ),
              OutlinedButton.icon(
                icon: const Icon(Icons.undo),
                label: const Text('إرجاع أو استبدال'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ProductHistoryScreen(saleId: sale.id),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
