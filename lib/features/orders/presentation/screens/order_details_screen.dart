import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../inventory/utils/product_images.dart';
import '../../data/order_repository.dart';
import '../../domain/models/order_model.dart';
import '../providers/orders_provider.dart';

const _gold = Color(0xFFC6A449);

/// تفاصيل الطلبية — تُستعمل كشاشة مستقلة (هاتف) أو كعمود جانبي (ويندوز).
class OrderDetailsScreen extends ConsumerWidget {
  final String orderId;

  /// true عند العرض داخل تخطيط عمودين (بلا AppBar خاص).
  final bool embedded;

  const OrderDetailsScreen({super.key, required this.orderId, this.embedded = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orderAsync = ref.watch(orderByIdProvider(orderId));

    final body = orderAsync.when(
      data: (order) {
        if (order == null) {
          return const Center(child: Text('لم تعد هذه الطلبية موجودة'));
        }
        return _OrderBody(order: order);
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('خطأ: $e')),
    );

    if (embedded) return body;

    return Scaffold(
      appBar: AppBar(
        title: Text(orderAsync.value?.orderNumber ?? 'تفاصيل الطلبية'),
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: body,
    );
  }
}

class _OrderBody extends ConsumerWidget {
  final StoreOrder order;

  const _OrderBody({required this.order});

  static final _dateFormat = DateFormat('yyyy-MM-dd HH:mm');

  Future<void> _launch(BuildContext context, Uri uri) async {
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذّر فتح: ${uri.toString()}')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('خطأ: $e')));
      }
    }
  }

  String _whatsappText() {
    final lines = [
      'السلام عليكم ${order.customer.fullName}،',
      'بخصوص طلبيتكم رقم ${order.orderNumber} من محل طه للألبسة النسائية.',
      '',
      ...order.items.map((i) =>
          '• ${i.name}${i.size.isNotEmpty ? ' — مقاس ${i.size}' : ''}'
          '${i.color.isNotEmpty ? ' — ${i.color}' : ''} × ${i.qty}'),
      '',
      'المجموع: ${order.total.toStringAsFixed(2)} د.ج',
    ];
    return lines.join('\n');
  }

  Future<void> _changeStatus(BuildContext context, WidgetRef ref, String newStatus) async {
    final userName = ref.read(currentUserProvider).value?.name ?? 'مستخدم';

    if (newStatus == OrderStatus.cancelled) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('إلغاء الطلبية'),
          content: const Text('سيتم إرجاع الكميات المحجوزة إلى المخزون. هل تريد المتابعة؟'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('إلغاء الطلبية', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );
      if (confirm != true) return;
    }

    try {
      await ref.read(orderRepositoryProvider).updateStatus(
            order: order,
            newStatus: newStatus,
            byUserName: userName,
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('تم تحديث الحالة إلى «${OrderStatus.label(newStatus)}» ✓'),
          backgroundColor: Colors.green,
        ));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(e.toString().replaceAll('Exception: ', '')),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 5),
        ));
      }
    }
  }

  Future<void> _editDeposit(BuildContext context, WidgetRef ref) async {
    final amountController =
        TextEditingController(text: order.deposit.required > 0 ? order.deposit.required.toString() : '');
    final methodController = TextEditingController(text: order.deposit.method);
    bool paid = order.deposit.isPaid;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('حالة العربون'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: amountController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'مبلغ العربون (د.ج)', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: methodController,
                  decoration: const InputDecoration(
                    labelText: 'طريقة الدفع (CCP / BaridiMob / نقداً)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  value: paid,
                  onChanged: (v) => setDlg(() => paid = v),
                  activeThumbColor: Colors.green,
                  contentPadding: EdgeInsets.zero,
                  title: Text(paid ? 'مدفوع' : 'غير مدفوع',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
                const Text(
                  'لا تُسجَّل هنا أي أرقام بطاقات أو بيانات بنكية.',
                  style: TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
          ],
        ),
      ),
    );

    if (saved != true) return;

    try {
      await ref.read(orderRepositoryProvider).updateDeposit(
            orderId: order.id,
            paid: paid,
            amount: double.tryParse(amountController.text) ?? 0,
            method: methodController.text.trim(),
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم تحديث حالة العربون ✓'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('خطأ: $e'), backgroundColor: Colors.red));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prices = ref.watch(currentPricesProvider);
    final nextStatus = OrderStatus.next(order.status);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // ── الترويسة ──
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(
              colors: [Color(0xFFB59AB2), Color(0xFFA2829F)],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(order.orderNumber,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                  ),
                  _StatusChip(status: order.status),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${order.createdAt != null ? _dateFormat.format(order.createdAt!) : '—'}'
                '${order.isInquiry ? '  •  استفسار' : ''}',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // ── الزبونة ──
        _Section(
          title: 'بيانات الزبونة',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _InfoRow(icon: Icons.person_outline, label: 'الاسم', value: order.customer.fullName),
              _InfoRow(icon: Icons.phone_outlined, label: 'الهاتف', value: order.customer.phone),
              _InfoRow(icon: Icons.map_outlined, label: 'الولاية', value: order.customer.wilaya),
              if (order.customer.address.isNotEmpty)
                _InfoRow(
                    icon: Icons.location_on_outlined,
                    label: 'العنوان',
                    value: order.customer.address),
              if (order.customer.notes.isNotEmpty)
                _InfoRow(icon: Icons.notes, label: 'ملاحظات', value: order.customer.notes),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () =>
                          _launch(context, Uri.parse('tel:${order.customer.phone}')),
                      icon: const Icon(Icons.call, size: 18),
                      label: const Text('اتصال'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green, foregroundColor: Colors.white),
                      onPressed: () {
                        final phone = order.customer.phone.replaceFirst(RegExp(r'^0'), '213');
                        _launch(
                          context,
                          Uri.parse(
                              'https://wa.me/$phone?text=${Uri.encodeComponent(_whatsappText())}'),
                        );
                      },
                      icon: const Icon(Icons.chat, size: 18),
                      label: const Text('واتساب'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        // ── المنتجات ──
        _Section(
          title: 'المنتجات (${order.totalQuantity})',
          child: Column(
            children: order.items.map((item) {
              final currentPrice = prices[item.productId];
              // تحذير التلاعب بالأسعار: العميل يرسل السعر، فنقارنه بالكتالوج.
              final mismatch = currentPrice != null && (currentPrice - item.price).abs() > 0.01;

              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                        width: 54,
                        height: 68,
                        child: item.image.isNotEmpty
                            ? ProductImageView(source: item.image, thumbnailWidth: 160)
                            : Container(
                                color: const Color(0xFFF3EFF2),
                                child: const Icon(Icons.checkroom, color: Colors.grey),
                              ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.name,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                          if (item.size.isNotEmpty || item.color.isNotEmpty)
                            Text(
                              [
                                if (item.size.isNotEmpty) 'مقاس ${item.size}',
                                if (item.color.isNotEmpty) item.color,
                              ].join(' • '),
                              style: const TextStyle(fontSize: 11, color: Colors.grey),
                            ),
                          Text('${item.price.toStringAsFixed(2)} د.ج × ${item.qty}',
                              style: const TextStyle(fontSize: 12)),
                          if (mismatch)
                            Container(
                              margin: const EdgeInsets.only(top: 4),
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.orange.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.warning_amber_rounded,
                                      size: 13, color: Colors.orange),
                                  const SizedBox(width: 4),
                                  Text(
                                    'السعر الحالي ${currentPrice.toStringAsFixed(2)} د.ج — تحقّق',
                                    style: const TextStyle(
                                        fontSize: 10,
                                        color: Colors.orange,
                                        fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    Text('${item.total.toStringAsFixed(2)} د.ج',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
              );
            }).toList(),
          ),
        ),

        // ── المبالغ ──
        _Section(
          title: 'المبالغ',
          child: Column(
            children: [
              _AmountRow(label: 'المجموع الفرعي', value: order.subtotal),
              if (order.deliveryFee > 0)
                _AmountRow(label: 'رسوم التوصيل', value: order.deliveryFee),
              const Divider(),
              _AmountRow(label: 'الإجمالي', value: order.total, bold: true),
              const SizedBox(height: 12),
              InkWell(
                onTap: () => _editDeposit(context, ref),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: (order.deposit.isPaid ? Colors.green : Colors.orange).withOpacity(0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: (order.deposit.isPaid ? Colors.green : Colors.orange)
                            .withOpacity(0.35)),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        order.deposit.isPaid ? Icons.check_circle : Icons.pending_actions,
                        color: order.deposit.isPaid ? Colors.green : Colors.orange,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'العربون: ${order.deposit.isPaid ? 'مدفوع' : 'غير مدفوع'}',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                            Text(
                              order.deposit.required > 0
                                  ? '${order.deposit.required.toStringAsFixed(2)} د.ج'
                                      '${order.deposit.method.isNotEmpty ? ' • ${order.deposit.method}' : ''}'
                                  : 'اضغط للتحديد',
                              style: const TextStyle(fontSize: 11, color: Colors.grey),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.edit, size: 16, color: Colors.grey),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),

        // ── تغيير الحالة ──
        _Section(
          title: 'حالة الطلبية',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in OrderStatus.flow)
                    _StatusStep(
                      status: s,
                      isCurrent: order.status == s,
                      isPast: OrderStatus.flow.indexOf(order.status) > OrderStatus.flow.indexOf(s),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              if (nextStatus != null && !order.isCancelled)
                ElevatedButton.icon(
                  onPressed: () => _changeStatus(context, ref, nextStatus),
                  icon: const Icon(Icons.arrow_forward),
                  label: Text('نقل إلى «${OrderStatus.label(nextStatus)}»'),
                ),
              if (nextStatus == OrderStatus.confirmed)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('التأكيد يحجز الكميات في المخزون.',
                      style: TextStyle(fontSize: 11, color: Colors.grey)),
                ),
              if (nextStatus == OrderStatus.shipped)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('الإرسال يخصم الكميات فعلياً من المخزون.',
                      style: TextStyle(fontSize: 11, color: Colors.grey)),
                ),
              if (!order.isCancelled) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                  onPressed: () => _changeStatus(context, ref, OrderStatus.cancelled),
                  icon: const Icon(Icons.close),
                  label: const Text('إلغاء الطلبية'),
                ),
              ],
            ],
          ),
        ),

        // ── السجل ──
        if (order.statusHistory.isNotEmpty)
          _Section(
            title: 'سجل الحالات',
            child: Column(
              children: order.statusHistory.reversed.map((e) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      const Icon(Icons.circle, size: 7, color: _gold),
                      const SizedBox(width: 8),
                      Expanded(child: Text(OrderStatus.label(e.status),
                          style: const TextStyle(fontSize: 12))),
                      Text(
                        '${e.at != null ? _dateFormat.format(e.at!) : ''}'
                        '${e.by.isNotEmpty ? ' • ${e.by}' : ''}',
                        style: const TextStyle(fontSize: 10, color: Colors.grey),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  final Widget child;
  const _Section({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.75),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.black.withOpacity(0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _InfoRow({required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: Colors.grey),
          const SizedBox(width: 8),
          Text('$label: ', style: const TextStyle(fontSize: 12, color: Colors.grey)),
          Expanded(
            child: Text(value,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

class _AmountRow extends StatelessWidget {
  final String label;
  final double value;
  final bool bold;
  const _AmountRow({required this.label, required this.value, this.bold = false});

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: bold ? 16 : 13,
      fontWeight: bold ? FontWeight.bold : FontWeight.normal,
      color: bold ? const Color(0xFFA2829F) : null,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: style),
          Text('${value.toStringAsFixed(2)} د.ج', style: style),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String status;
  const _StatusChip({required this.status});

  static Color colorOf(String status) {
    switch (status) {
      case OrderStatus.pending:
        return Colors.orange;
      case OrderStatus.confirmed:
        return Colors.blue;
      case OrderStatus.preparing:
        return Colors.purple;
      case OrderStatus.shipped:
        return Colors.teal;
      case OrderStatus.delivered:
        return Colors.green;
      case OrderStatus.cancelled:
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        OrderStatus.label(status),
        style: TextStyle(
            color: colorOf(status), fontSize: 11, fontWeight: FontWeight.bold),
      ),
    );
  }
}

class _StatusStep extends StatelessWidget {
  final String status;
  final bool isCurrent;
  final bool isPast;
  const _StatusStep({required this.status, required this.isCurrent, required this.isPast});

  @override
  Widget build(BuildContext context) {
    final color = _StatusChip.colorOf(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isCurrent ? color : (isPast ? color.withOpacity(0.12) : Colors.grey.withOpacity(0.08)),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: isCurrent ? color : Colors.transparent),
      ),
      child: Text(
        OrderStatus.label(status),
        style: TextStyle(
          fontSize: 11,
          fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
          color: isCurrent ? Colors.white : (isPast ? color : Colors.grey),
        ),
      ),
    );
  }
}
