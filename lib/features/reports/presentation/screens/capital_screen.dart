import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/app_navigation_drawer.dart';
import '../../../cashbox/presentation/providers/cashbox_provider.dart';
import '../../../inventory/presentation/providers/inventory_provider.dart';
import '../providers/reports_provider.dart';

/// قسم «رأس المال»: ما يملكه المحل، ومقدار زكاته.
///
/// مفصول عن التقارير عمداً — التقارير عن حركة البيع والمصاريف، وهذا عن
/// الثروة نفسها. ومحميّ بالرمز السرّي مثل بقية الأقسام الحسّاسة.
class CapitalScreen extends ConsumerWidget {
  const CapitalScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final normalCapital = ref.watch(normalStockCapitalProvider);
    final specialCapital = ref.watch(specialStockValueProvider);
    final onlineCapital = ref.watch(onlineStockValueProvider);
    final zakat = ref.watch(zakatProvider);

    final normalRetail = ref.watch(inventoryRetailValueProvider);
    final specialRetail = ref.watch(specialStockRetailValueProvider);
    final onlineRetail = ref.watch(onlineStockRetailValueProvider);
    final cash = ref.watch(cashboxBalanceProvider);
    final credits = ref.watch(receivablesProvider);
    final reservedCapital = ref.watch(reservedStockCapitalProvider);
    final heldCapital = ref.watch(heldStockCapitalProvider);
    final reservedZakat = ref.watch(reservedForZakatProvider);
    final zakatBase = ref.watch(zakatBaseProvider);

    final normalCount = ref.watch(inventoryProvider).value?.length ?? 0;
    final specialCount = ref.watch(specialStockProvider).value?.length ?? 0;
    final onlineCount = ref.watch(onlineStockProvider).value?.length ?? 0;

    return Scaffold(
      drawer: const AppNavigationDrawer(),
      appBar: AppBar(title: const Text('رأس المال')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
        children: [
          _CapitalCard(
            title: 'رأس المال',
            subtitle: 'قيمة المخزون العادي بسعر الشراء',
            value: normalCapital,
            icon: Icons.inventory_2,
            color: const Color(0xFFA2829F),
            details: [
              _Detail('عدد الأنواع', '$normalCount'),
              _Detail('قيمته بسعر البيع', normalRetail),
            ],
          ),
          const SizedBox(height: 12),
          _CapitalCard(
            title: 'رأس المال في المخزون الخاص',
            subtitle: 'بضاعة موضوعة جانباً — خارج رأس المال العادي',
            value: specialCapital,
            icon: Icons.lock_outline,
            color: const Color(0xFF6A5C8C),
            details: [
              _Detail('عدد الأنواع', '$specialCount'),
              _Detail('قيمته بسعر البيع', specialRetail),
            ],
          ),
          const SizedBox(height: 12),
          _CapitalCard(
            title: 'رأس المال في المخزون الإلكتروني',
            subtitle: 'بضاعة مخصّصة للبيع عبر الإنترنت',
            value: onlineCapital,
            icon: Icons.shopping_bag_outlined,
            color: const Color(0xFF00838F),
            details: [
              _Detail('عدد الأنواع', '$onlineCount'),
              _Detail('قيمته بسعر البيع', onlineRetail),
            ],
          ),
          const SizedBox(height: 12),
          _CapitalCard(
            title: 'بضاعة محجوزة',
            subtitle: 'خرجت من المخزون ولم تُسلَّم بعد (بسعر الشراء)',
            value: reservedCapital + heldCapital,
            icon: Icons.bookmark_outline,
            color: Colors.purple,
            details: [
              _Detail('الفارسمون', reservedCapital),
              _Detail('السلال المعلّقة (الانتظار)', heldCapital),
            ],
          ),
          const SizedBox(height: 12),
          _CapitalCard(
            title: 'الزكاة',
            subtitle: 'وعاء الزكاة × 2.5٪',
            value: zakat,
            icon: Icons.volunteer_activism,
            color: const Color(0xFF2E7D32),
            details: [
              _Detail('المخزون العادي (بسعر البيع)', normalRetail),
              _Detail('المخزون الخاص (بسعر البيع)', specialRetail),
              _Detail('المخزون الإلكتروني (بسعر البيع)', onlineRetail),
              _Detail('نقود الصندوق', cash),
              _Detail('كريديات الزبائن', credits),
              _Detail('باقي الفارسمون والسلال المعلّقة', reservedZakat),
              _Detail('مجموع الوعاء', zakatBase, bold: true),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey.withOpacity(0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Text(
              'الزكاة تُحسب على المخزون العادي والخاص والإلكتروني معاً بسعر '
              'البيع، مع نقود الصندوق وكريديات الزبائن المنتظرة وما بقي من '
              'الفارسمون. '
              'المخزونان الخاص والإلكتروني خارج رأس المال العادي، لكنهما '
              'داخل الزكاة لأنهما مال مملوك.',
              style: TextStyle(fontSize: 11.5, color: Colors.grey),
            ),
          ),
        ],
      ),
    );
  }
}

class _Detail {
  final String label;
  final Object value; // رقم يُنسَّق، أو نصّ يُعرض كما هو
  final bool bold;
  const _Detail(this.label, this.value, {this.bold = false});
}

class _CapitalCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final double value;
  final IconData icon;
  final Color color;
  final List<_Detail> details;

  const _CapitalCard({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.icon,
    required this.color,
    this.details = const [],
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.25)),
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(0.10),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: color)),
                    const SizedBox(height: 2),
                    Text(subtitle,
                        style: const TextStyle(
                            fontSize: 11, color: Color(0xFF9C8F98))),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text('${value.toStringAsFixed(2)} د.ج',
                style: TextStyle(
                    fontSize: 30, fontWeight: FontWeight.bold, color: color)),
          ),
          if (details.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 8),
            ...details.map((d) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2.5),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(d.label,
                            style: TextStyle(
                                fontSize: 12,
                                color: const Color(0xFF7A6B76),
                                fontWeight: d.bold
                                    ? FontWeight.bold
                                    : FontWeight.normal)),
                      ),
                      Text(
                        d.value is num
                            ? '${(d.value as num).toStringAsFixed(2)} د.ج'
                            : '${d.value}',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight:
                              d.bold ? FontWeight.bold : FontWeight.w600,
                          color: d.bold ? color : const Color(0xFF4A3546),
                        ),
                      ),
                    ],
                  ),
                )),
          ],
        ],
      ),
    );
  }
}
