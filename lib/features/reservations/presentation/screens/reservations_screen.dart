import 'dart:async';

import '../../../sms/data/sms_events.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
import '../providers/reservation_provider.dart';
import '../../data/reservation_repository.dart';
import '../../../../shared/widgets/app_navigation_drawer.dart';
import '../../../../shared/widgets/old_stock_banner.dart';
import '../../../../shared/widgets/section_search_field.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../domain/models/reservation_model.dart';
import '../../../reports/presentation/screens/product_history_screen.dart';

String _money(double v) => '${v.toStringAsFixed(2)} د.ج';

String _errorText(Object e) => '$e'.replaceAll('Exception: ', '');

class ReservationsScreen extends ConsumerStatefulWidget {
  const ReservationsScreen({super.key, this.receiptId});

  /// حجز مُسح وصله: يُعرض وحده مفتوحاً.
  final String? receiptId;

  @override
  ConsumerState<ReservationsScreen> createState() => _ReservationsScreenState();
}

class _ReservationsScreenState extends ConsumerState<ReservationsScreen> {
  static final _date = DateFormat('yyyy-MM-dd HH:mm');

  String _query = '';
  bool _showAll = false;

  String get _userId => ref.read(currentUserProvider).value?.uid ?? '';

  /// البحث بالاسم أو الهاتف أو اسم منتج محجوز.
  List<Reservation> _filter(List<Reservation> list) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return list;
    return list.where((r) {
      if (r.customerName.toLowerCase().contains(q)) return true;
      if (r.phoneNumber.toLowerCase().contains(q)) return true;
      return r.items.any((i) => i.product.name.toLowerCase().contains(q));
    }).toList();
  }

  void _say(String text, {Color? color}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(text), backgroundColor: color));
  }

  @override
  Widget build(BuildContext context) {
    final reservationsAsync = ref.watch(reservationsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('الفارسمون (حجز المنتجات)'),
      ),
      drawer: const AppNavigationDrawer(),
      body: reservationsAsync.when(
        data: (all) {
          if (all.isEmpty) {
            return const Center(child: Text('لا يوجد فارسمون مسجل'));
          }
          final scanned = _showAll || widget.receiptId == null
              ? const <Reservation>[]
              : all.where((r) => r.id == widget.receiptId).toList();
          final reservations = scanned.isNotEmpty ? scanned : _filter(all);
          final old =
              all.where((r) => r.isActive && !r.stockTaken).toList();
          return Column(children: [
            if (old.isNotEmpty && scanned.isEmpty)
              OldStockBanner(
                  count: old.length, onTake: () => _takeOldStock(old)),
            if (scanned.isNotEmpty)
              Card(
                margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                color: const Color(0xFFFFF4D6),
                child: ListTile(
                  leading: const Icon(Icons.qr_code_2),
                  title: const Text('حجز الوصل الممسوح'),
                  trailing: TextButton(
                    onPressed: () => setState(() => _showAll = true),
                    child: const Text('إظهار الكل'),
                  ),
                ),
              )
            else
              SectionSearchField(
                hint: 'ابحث بالاسم أو الهاتف أو المنتج...',
                resultCount: reservations.length,
                onChanged: (v) => setState(() => _query = v),
              ),
            if (reservations.isEmpty)
              const Expanded(
                  child: Center(
                      child: Text('لا يوجد حجز مطابق للبحث',
                          style: TextStyle(color: Colors.grey))))
            else
              Expanded(
                child: ListView.builder(
                  itemCount: reservations.length,
                  itemBuilder: (context, index) =>
                      _card(reservations[index], open: scanned.isNotEmpty),
                ),
              ),
          ]);
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, st) => Center(child: Text('خطأ: $e')),
      ),
    );
  }

  Widget _card(Reservation res, {required bool open}) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: ExpansionTile(
        key: ValueKey('${res.id}-$open'),
        initiallyExpanded: open,
        title: Text(res.customerName,
            style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(
            'الباقي: ${_money(res.remainingAmount)} - الحالة: ${_getStatusText(res.status)}'),
        childrenPadding: const EdgeInsets.all(16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('رقم الهاتف: ${res.phoneNumber}'),
          Text('الإجمالي: ${_money(res.totalAmount)}'),
          Text('المدفوع: ${_money(res.paidAmount)}'),
          const Divider(),
          const Text('المنتجات المحجوزة:'),
          ...res.items.map(
              (item) => Text('- ${item.product.name} (${item.quantity})')),
          if (res.payments.isNotEmpty) ...[
            const Divider(),
            const Text('الدفعات:'),
            for (final p in res.payments)
              Text('- ${_money(p.amount)} • ${_date.format(p.at)}'),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                // حجز سُلّم صار فاتورة: يمكن إرجاع منتج منها.
                if (res.status == 'completed' && open)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.undo),
                    label: const Text('إرجاع أو استبدال'),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ProductHistoryScreen(saleId: res.id),
                      ),
                    ),
                  ),
                // الحجز النشط يُلغى أولاً لتعود بضاعته إلى المخزون.
                if (!res.isActive)
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    tooltip: 'حذف الحجز من السجل',
                    onPressed: () => _delete(res),
                  ),
                if (res.isActive) ...[
                  TextButton(
                    onPressed: () => _cancel(res),
                    style: TextButton.styleFrom(foregroundColor: Colors.red),
                    child: const Text('إلغاء الحجز'),
                  ),
                  if (res.remainingAmount > 0.009)
                    ElevatedButton.icon(
                      icon: const Icon(Icons.payments_outlined, size: 18),
                      onPressed: () => _pay(res),
                      label: const Text('تسجيل دفعة'),
                    ),
                  ElevatedButton(
                    onPressed: () => _complete(res),
                    style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white),
                    child: Text(res.remainingAmount > 0.009
                        ? 'إكمال الدفع وتسليم'
                        : 'تسليم البضاعة'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _getStatusText(String status) {
    switch (status) {
      case 'active': return 'نشط';
      case 'completed': return 'مكتمل';
      case 'cancelled': return 'ملغى';
      default: return status;
    }
  }

  Future<void> _takeOldStock(List<Reservation> old) async {
    var done = 0;
    String? error;
    for (final r in old) {
      try {
        await ref.read(reservationRepositoryProvider).takeStock(r);
        done++;
      } catch (e) {
        error = '${r.customerName}: ${_errorText(e)}';
      }
    }
    _say(error ?? 'أُخرجت بضاعة $done حجز من المخزون ✓',
        color: error == null ? Colors.green : Colors.red);
  }

  Future<void> _delete(Reservation res) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد الحذف'),
        content: const Text('هل أنت متأكد من حذف هذا الحجز نهائياً؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (confirm == true) {
      unawaited(ref.read(reservationRepositoryProvider).deleteReservation(res.id));
    }
  }

  Future<void> _pay(Reservation res) async {
    final done = await showDialog<({double amount, double remaining, String id})>(
      context: context,
      builder: (_) => ReservationPaymentDialog(
        reservation: res,
        onPay: (amount) => ref
            .read(reservationRepositoryProvider)
            .pay(res, amount, userId: _userId),
      ),
    );
    if (done == null) return;
    unawaited(ref.read(smsEventsProvider).reservationPayment(
          paymentId: done.id,
          name: res.customerName,
          phone: res.phoneNumber,
          customerId: res.customerId,
          amount: done.amount,
          total: res.totalAmount,
          remainingAfter: done.remaining,
        ));
    _say(
        done.remaining > 0.009
            ? 'سُجّلت الدفعة ✓ الباقي ${_money(done.remaining)}'
            : 'اكتمل الدفع ✓ بقي تسليم البضاعة',
        color: Colors.green);
  }

  Future<void> _complete(Reservation res) async {
    final left = res.remainingAmount > 0 ? res.remainingAmount : 0.0;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _BusyDialog(
        title: 'تأكيد التسليم',
        content: Text(left > 0.009
            ? 'سيُدفع الباقي ${_money(left)} وتُسلَّم البضاعة.'
            : 'الثمن مدفوع كاملاً. تُسلَّم البضاعة.'),
        actions: {
          'تأكيد': () => ref
              .read(reservationRepositoryProvider)
              .pay(res, left, deliver: true, userId: _userId),
        },
      ),
    );
    if (ok != true) return;
    unawaited(ref.read(smsEventsProvider).reservationCompleted(
          reservationId: res.id,
          name: res.customerName,
          phone: res.phoneNumber,
          customerId: res.customerId,
          total: res.totalAmount,
        ));
    _say('تم إكمال التسليم بنجاح', color: Colors.green);
  }

  Future<void> _cancel(Reservation res) async {
    Future<void> run(bool refund) => ref
        .read(reservationRepositoryProvider)
        .cancelReservation(res, refund: refund, userId: _userId);

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _BusyDialog(
        title: 'إلغاء الحجز',
        content: Text(res.paidAmount > 0
            ? 'تعود البضاعة إلى المخزون. دفعت الزبونة '
                '${_money(res.paidAmount)}: هل تردّها لها؟'
            : 'تعود البضاعة إلى المخزون.'),
        actions: res.paidAmount > 0
            ? {
                'المال يبقى للمحل': () => run(false),
                'ردّ المال للزبونة': () => run(true),
              }
            : {'إلغاء الحجز': () => run(true)},
      ),
    );
    if (ok == true) _say('أُلغي الحجز وعادت البضاعة إلى المخزون ✓');
  }
}

/// نافذة تأكيد تبقى مفتوحة حتى تنجح العملية، ولا تقبل ضغطتين.
class _BusyDialog extends StatefulWidget {
  const _BusyDialog({
    required this.title,
    required this.content,
    required this.actions,
  });

  final String title;
  final Widget content;
  final Map<String, Future<Object?> Function()> actions;

  @override
  State<_BusyDialog> createState() => _BusyDialogState();
}

class _BusyDialogState extends State<_BusyDialog> {
  bool _busy = false;
  String? _error;

  Future<void> _run(Future<Object?> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = _errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          widget.content,
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(_error!, style: const TextStyle(color: Colors.red)),
            ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('رجوع')),
        for (final a in widget.actions.entries)
          ElevatedButton(
            onPressed: _busy ? null : () => _run(a.value),
            child: Text(a.key),
          ),
      ],
    );
  }
}

/// بطاقة دفعة من ثمن الفارسمون.
class ReservationPaymentDialog extends StatefulWidget {
  const ReservationPaymentDialog({
    super.key,
    required this.reservation,
    required this.onPay,
  });

  final Reservation reservation;
  final Future<({double remaining, String paymentId})> Function(double amount)
      onPay;

  @override
  State<ReservationPaymentDialog> createState() =>
      _ReservationPaymentDialogState();
}

class _ReservationPaymentDialogState extends State<ReservationPaymentDialog> {
  final _controller = TextEditingController();
  bool _busy = false;
  String? _error;

  double get _amount =>
      double.tryParse(_controller.text.trim().replaceAll(',', '.')) ?? 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amount = _amount;
    final left = widget.reservation.remainingAmount;
    if (amount <= 0 || amount > left + 0.009) {
      setState(() => _error =
          amount <= 0 ? 'اكتب المبلغ المدفوع' : 'أكبر من الباقي (${_money(left)})');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await widget.onPay(amount);
      if (mounted) {
        Navigator.pop(context,
            (amount: amount, remaining: r.remaining, id: r.paymentId));
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = _errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final res = widget.reservation;
    final after = res.remainingAmount - _amount;
    return AlertDialog(
      title: Text('دفعة ${res.customerName}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('الباقي الآن: ${_money(res.remainingAmount)}'),
          const SizedBox(height: 12),
          TextField(
            key: const Key('reservation-pay-amount'),
            controller: _controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'المبلغ المدفوع',
              border: const OutlineInputBorder(),
              errorText: _error,
              errorMaxLines: 3,
            ),
            onChanged: (_) => setState(() => _error = null),
          ),
          const SizedBox(height: 12),
          Text(
            'يبقى بعدها: ${_money(after < 0 ? 0 : after)}',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('رجوع')),
        ElevatedButton(
            onPressed: _busy ? null : _submit, child: const Text('تسجيل')),
      ],
    );
  }
}
