import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../shared/widgets/app_navigation_drawer.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../settings/data/settings_repository.dart';
import '../../../../shared/services/print_queue_service.dart';
import '../../../../shared/services/remote_print.dart';
import '../../data/order_repository.dart';
import '../../domain/models/order_model.dart';
import '../../utils/order_label_service.dart';
import '../providers/orders_provider.dart';
import 'order_details_screen.dart';
import '../../../settings/data/print_design_repository.dart';

class OrdersScreen extends ConsumerStatefulWidget {
  const OrdersScreen({super.key});

  @override
  ConsumerState<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends ConsumerState<OrdersScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  String _statusFilter = '';
  String _wilayaFilter = '';
  String? _selectedId; // للتخطيط ذي العمودين على ويندوز

  static final _dateFormat = DateFormat('yyyy-MM-dd HH:mm');

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// يفتح واجهة المتجر الإلكتروني في المتصفّح.
  Future<void> _openOnlineStore() async {
    final uri = Uri.parse(kOnlineStoreUrl);
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذّر فتح $kOnlineStoreUrl')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطأ: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _printLabel(StoreOrder order) async {
    try {
      // تأكيد الطلب من الهاتف يطبع الملصق على حاسوب المحل.
      final where = await RemotePrint.run(
        ref,
        kind: PrintJobKind.orderLabel,
        refId: order.id,
        localPrint: () => OrderLabelService.printLabel(
          order,
          settings: ref.read(printSettingsProvider),
          design: ref.read(printDesignProvider),
        ),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(switch (where) {
            PrintTarget.local => 'طُبع ملصق ${order.orderNumber} ✓',
            PrintTarget.sentToPc => 'أُرسل ملصق ${order.orderNumber} إلى الحاسوب 🖨',
            PrintTarget.failed => 'تعذّر إرسال الملصق إلى الحاسوب',
          }),
          backgroundColor:
              where == PrintTarget.failed ? Colors.orange : Colors.green,
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطأ في الطباعة: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _deleteOrder(StoreOrder order) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red),
            SizedBox(width: 8),
            Expanded(child: Text('حذف الطلبية', style: TextStyle(color: Colors.red))),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${order.orderNumber} — ${order.customer.fullName}'),
            const SizedBox(height: 10),
            const Text(
              'تُحذف الطلبية نهائياً. إن كانت مؤكَّدة أو قيد التحضير فالأفضل '
              'إلغاؤها أولاً حتى تُرجَع الكميات المحجوزة إلى المخزون.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red, foregroundColor: Colors.white),
            icon: const Icon(Icons.delete_forever),
            label: const Text('حذف نهائي'),
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await ref.read(orderRepositoryProvider).deleteOrder(order.id);
      if (mounted) {
        if (_selectedId == order.id) setState(() => _selectedId = null);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('تم حذف الطلبية ✓'),
          backgroundColor: Colors.green,
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطأ في الحذف: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  List<StoreOrder> _filter(List<StoreOrder> orders) {
    final q = _query.trim().toLowerCase();
    return orders.where((o) {
      if (_statusFilter.isNotEmpty && o.status != _statusFilter) return false;
      if (_wilayaFilter.isNotEmpty && o.customer.wilaya != _wilayaFilter) return false;
      if (q.isEmpty) return true;
      return o.orderNumber.toLowerCase().contains(q) ||
          o.customer.fullName.toLowerCase().contains(q) ||
          o.customer.phone.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final ordersAsync = ref.watch(ordersProvider);
    final stats = ref.watch(ordersStatsProvider);
    final isWide = MediaQuery.sizeOf(context).width >= 1000;

    return Scaffold(
      drawer: const AppNavigationDrawer(),
      appBar: AppBar(
        title: const Text('الطلبات'),
        backgroundColor: Colors.white,
        elevation: 0,
        actions: [
          TextButton.icon(
            onPressed: _openOnlineStore,
            icon: const Icon(Icons.storefront, size: 18),
            label: const Text('المتجر الإلكتروني'),
          ),
        ],
      ),
      body: ordersAsync.when(
        data: (orders) {
          final wilayas = {
            for (final o in orders)
              if (o.customer.wilaya.isNotEmpty) o.customer.wilaya
          }.toList()
            ..sort();
          final visible = _filter(orders);

          final list = _buildList(visible, orders.isEmpty, isWide);

          return Column(
            children: [
              _buildStats(stats),
              _buildFilters(wilayas),
              const SizedBox(height: 4),
              Expanded(
                child: isWide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(width: 380, child: list),
                          const VerticalDivider(width: 1),
                          Expanded(
                            child: _selectedId == null
                                ? const Center(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.receipt_long, size: 60, color: Colors.grey),
                                        SizedBox(height: 12),
                                        Text('اختر طلبية لعرض تفاصيلها',
                                            style: TextStyle(color: Colors.grey)),
                                      ],
                                    ),
                                  )
                                : OrderDetailsScreen(orderId: _selectedId!, embedded: true),
                          ),
                        ],
                      )
                    : list,
              ),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('خطأ: $e')),
      ),
    );
  }

  Widget _buildStats(({int today, int pending, double confirmedTotal}) stats) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      child: Row(
        children: [
          _StatCard(
              label: 'طلبات اليوم',
              value: '${stats.today}',
              icon: Icons.today,
              color: Colors.blue),
          const SizedBox(width: 8),
          _StatCard(
              label: 'بانتظار التأكيد',
              value: '${stats.pending}',
              icon: Icons.pending_actions,
              color: Colors.orange),
          const SizedBox(width: 8),
          _StatCard(
              label: 'مبيعات مؤكَّدة',
              value: '${stats.confirmedTotal.toStringAsFixed(0)} د.ج',
              icon: Icons.trending_up,
              color: Colors.green),
        ],
      ),
    );
  }

  Widget _buildFilters(List<String> wilayas) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        children: [
          TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            style: const TextStyle(color: Color(0xFF4A3546)),
            decoration: InputDecoration(
              hintText: 'ابحث بالاسم أو الهاتف أو رقم الطلبية...',
              hintStyle: const TextStyle(color: Colors.grey),
              prefixIcon: const Icon(Icons.search, color: Colors.grey),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear, color: Colors.grey),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                    ),
              filled: true,
              fillColor: Colors.white.withOpacity(0.85),
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 34,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _FilterChip(
                  label: 'الكل',
                  selected: _statusFilter.isEmpty,
                  onTap: () => setState(() => _statusFilter = ''),
                ),
                for (final s in [...OrderStatus.flow, OrderStatus.cancelled])
                  _FilterChip(
                    label: OrderStatus.label(s),
                    selected: _statusFilter == s,
                    onTap: () => setState(() => _statusFilter = _statusFilter == s ? '' : s),
                  ),
                if (wilayas.isNotEmpty) ...[
                  const VerticalDivider(width: 16),
                  for (final w in wilayas)
                    _FilterChip(
                      label: w,
                      selected: _wilayaFilter == w,
                      onTap: () => setState(() => _wilayaFilter = _wilayaFilter == w ? '' : w),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(List<StoreOrder> visible, bool noOrdersAtAll, bool isWide) {
    if (visible.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.inbox_outlined, size: 60, color: Colors.grey),
            const SizedBox(height: 12),
            Text(
              noOrdersAtAll ? 'لا توجد طلبات بعد' : 'لا توجد طلبات مطابقة',
              style: const TextStyle(color: Colors.grey),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      itemCount: visible.length,
      itemBuilder: (context, index) {
        final order = visible[index];
        final selected = isWide && _selectedId == order.id;
        final phone = MediaQuery.sizeOf(context).width < 600;

        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          color: selected ? const Color(0xFFA2829F).withOpacity(0.10) : null,
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: _statusColor(order.status).withOpacity(0.12),
              child: Icon(
                order.isInquiry ? Icons.help_outline : Icons.shopping_bag_outlined,
                color: _statusColor(order.status),
                size: 20,
              ),
            ),
            title: Row(
              children: [
                Expanded(
                  child: Text(order.orderNumber,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: _statusColor(order.status).withOpacity(0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    OrderStatus.label(order.status),
                    style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: _statusColor(order.status)),
                  ),
                ),
              ],
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${order.customer.fullName} • ${order.customer.phone}',
                    style: const TextStyle(fontSize: 12)),
                Text(
                  '${order.customer.wilaya}'
                  '${order.createdAt != null ? ' • ${_dateFormat.format(order.createdAt!)}' : ''}',
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
                if (phone)
                  Text(
                    '${order.total.toStringAsFixed(0)} د.ج',
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: _statusColor(order.status),
                        fontSize: 13),
                  ),
              ],
            ),
            // في الهاتف: السعر تحت الاسم والأزرار في قائمة، ليبقى للكتابة مكان.
            trailing: phone
                ? PopupMenuButton<String>(
                    onSelected: (v) =>
                        v == 'print' ? _printLabel(order) : _deleteOrder(order),
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                          value: 'print', child: Text('طباعة ملصق الطلبية')),
                      PopupMenuItem(
                          value: 'delete',
                          child: Text('حذف الطلبية',
                              style: TextStyle(color: Colors.red))),
                    ],
                  )
                : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${order.total.toStringAsFixed(0)} د.ج',
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: _statusColor(order.status),
                      fontSize: 13),
                ),
                IconButton(
                  icon: const Icon(Icons.local_printshop_outlined,
                      color: Color(0xFFA2829F), size: 20),
                  tooltip: 'طباعة ملصق الطلبية',
                  onPressed: () => _printLabel(order),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                  tooltip: 'حذف الطلبية',
                  onPressed: () => _deleteOrder(order),
                ),
              ],
            ),
            onTap: () {
              if (isWide) {
                setState(() => _selectedId = order.id);
              } else {
                context.push('/orders/${order.id}');
              }
            },
          ),
        );
      },
    );
  }

  static Color _statusColor(String status) {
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
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _StatCard(
      {required this.label, required this.value, required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: color.withOpacity(0.07),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 15, color: color),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(label,
                      style: TextStyle(fontSize: 10, color: color, fontWeight: FontWeight.w600),
                      overflow: TextOverflow.ellipsis),
                ),
              ],
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(value,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: color)),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: ChoiceChip(
        label: Text(label, style: const TextStyle(fontSize: 11)),
        selected: selected,
        onSelected: (_) => onTap(),
        visualDensity: VisualDensity.compact,
        selectedColor: const Color(0xFFA2829F).withOpacity(0.18),
      ),
    );
  }
}
