import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../shared/widgets/app_navigation_drawer.dart';
import '../../domain/models/order_model.dart';
import '../providers/orders_provider.dart';
import 'order_details_screen.dart';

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
              ],
            ),
            trailing: Text(
              '${order.total.toStringAsFixed(0)} د.ج',
              style: TextStyle(
                  fontWeight: FontWeight.bold, color: _statusColor(order.status), fontSize: 13),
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
