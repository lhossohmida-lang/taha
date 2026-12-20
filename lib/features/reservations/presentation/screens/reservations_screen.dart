import 'dart:async';

import '../../../sms/data/sms_events.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/reservation_provider.dart';
import '../../data/reservation_repository.dart';
import '../../../../shared/widgets/app_navigation_drawer.dart';
import '../../../../shared/widgets/section_search_field.dart';
import '../../domain/models/reservation_model.dart';
import '../../../reports/presentation/screens/product_history_screen.dart';

class ReservationsScreen extends ConsumerStatefulWidget {
  const ReservationsScreen({super.key, this.receiptId});

  /// حجز مُسح وصله: يُعرض وحده مفتوحاً.
  final String? receiptId;

  @override
  ConsumerState<ReservationsScreen> createState() => _ReservationsScreenState();
}

class _ReservationsScreenState extends ConsumerState<ReservationsScreen> {
  String _query = '';
  bool _showAll = false;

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
          return Column(children: [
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
            Expanded(child: ListView.builder(
            itemCount: reservations.length,
            itemBuilder: (context, index) {
              final res = reservations[index];
              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: ExpansionTile(
                  key: ValueKey('${res.id}-${scanned.isNotEmpty}'),
                  initiallyExpanded: scanned.isNotEmpty,
                  title: Text(res.customerName, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('الباقي: ${res.remainingAmount.toStringAsFixed(2)} د.ج - الحالة: ${_getStatusText(res.status)}'),
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('رقم الهاتف: ${res.phoneNumber}'),
                          Text('الإجمالي: ${res.totalAmount.toStringAsFixed(2)} د.ج'),
                          Text('العربون المدفوع: ${res.depositAmount.toStringAsFixed(2)} د.ج'),
                          const Divider(),
                          const Text('المنتجات المحجوزة:'),
                          ...res.items.map((item) => Text('- ${item.product.name} (${item.quantity})')),
                          const SizedBox(height: 12),
                          // حجز سُلّم صار فاتورة: يمكن إرجاع منتج منها.
                          if (res.status == 'completed' && scanned.isNotEmpty)
                            OutlinedButton.icon(
                              icon: const Icon(Icons.undo),
                              label: const Text('إرجاع أو استبدال'),
                              onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      ProductHistoryScreen(saleId: res.id),
                                ),
                              ),
                            ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.delete_outline, color: Colors.red),
                                tooltip: 'حذف الحجز من السجل',
                                onPressed: () async {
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
                                    ref.read(reservationRepositoryProvider).deleteReservation(res.id);
                                  }
                                },
                              ),
                              const Spacer(),
                              if (res.status == 'active') ...[
                                TextButton(
                                  onPressed: () {
                                    ref.read(reservationRepositoryProvider).cancelReservation(res.id);
                                  },
                                  style: TextButton.styleFrom(foregroundColor: Colors.red),
                                  child: const Text('إلغاء'),
                                ),
                                const SizedBox(width: 8),
                                ElevatedButton(
                                  onPressed: () {
                                    _showCompleteDialog(context, ref, res);
                                  },
                                  style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                                  child: const Text('إكمال الدفع وتسليم'),
                                ),
                              ],
                            ],
                          )
                        ],
                      ),
                    )
                  ],
                ),
              );
            },
          )),
          ]);
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, st) => Center(child: Text('خطأ: $e')),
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

  void _showCompleteDialog(BuildContext context, WidgetRef ref, res) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تأكيد التسليم'),
        content: Text('سيتم دفع الباقي ${res.remainingAmount.toStringAsFixed(2)} د.ج وإخراج المنتجات من المخزون.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('رجوع')),
          ElevatedButton(
            onPressed: () async {
              try {
                await ref.read(reservationRepositoryProvider).completeReservation(res);
                unawaited(ref.read(smsEventsProvider).reservationCompleted(
                      reservationId: res.id,
                      name: res.customerName,
                      phone: res.phoneNumber,
                      customerId: res.customerId,
                      total: res.totalAmount,
                    ));
                if (context.mounted) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إكمال التسليم بنجاح')));
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('خطأ: $e')));
                }
              }
            },
            child: const Text('تأكيد'),
          ),
        ],
      ),
    );
  }
}
