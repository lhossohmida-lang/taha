import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/glass_container.dart';
import '../../../../shared/widgets/app_navigation_drawer.dart';
import '../../../reports/presentation/screens/product_history_screen.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth > 800) {
          return const _DesktopDashboard();
        } else {
          return const _MobileDashboard();
        }
      },
    );
  }
}

class _DesktopDashboard extends StatelessWidget {
  const _DesktopDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        color: Colors.transparent,
        child: Stack(
          children: [
            Positioned(
              top: -150, left: -100,
              child: Container(
                width: 600, height: 600,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [const Color(0xFFA2829F).withValues(alpha: 0.15), Colors.transparent],
                    stops: const [0.0, 0.6],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: -150, right: -100,
              child: Container(
                width: 700, height: 700,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [const Color(0xFFC6A449).withValues(alpha: 0.15), Colors.transparent],
                    stops: const [0.0, 0.55],
                  ),
                ),
              ),
            ),
            Row(
              children: [
                const _DashboardSidebar(),
                Expanded(
                  child: Column(
                    children: [
                      const _DashboardAppBar(),
                      Expanded(
                        child: SingleChildScrollView(
                          child: Padding(
                            padding: const EdgeInsets.all(24.0),
                            child: const _DashboardContent(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DashboardSidebar extends StatelessWidget {
  const _DashboardSidebar();

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      width: 250,
      borderRadius: BorderRadius.zero,
      padding: EdgeInsets.zero,
      color: Colors.white.withValues(alpha: 0.4),
      borderColor: Colors.white.withValues(alpha: 0.3),
      child: Column(
        children: [
          // Logo Area
          Container(
            height: 180,
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Image.asset(
                'assets/images/logo_bg2.png',
                errorBuilder: (context, error, stackTrace) => Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.storefront, size: 64, color: AppTheme.primary),
                    const Text('Taha Boutique', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ),
          ),
          // Menu Items
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 16),
              children: [
                _SidebarItem(icon: Icons.shopping_cart, title: 'البيع', onTap: () => context.push('/sales')),
                _SidebarItem(icon: Icons.inventory_2, title: 'المخزون', onTap: () => context.push('/inventory')),
                _SidebarItem(icon: Icons.account_balance_wallet, title: 'صندوق النقود', onTap: () => context.push('/cashbox')),
                _SidebarItem(icon: Icons.bar_chart, title: 'التقارير', onTap: () => context.push('/reports')),
                _SidebarItem(icon: Icons.people, title: 'الكريديات', onTap: () => context.push('/credit')),
                _SidebarItem(icon: Icons.smart_toy, title: 'الذكاء الاصطناعي', onTap: () => context.push('/ai')),
                _SidebarItem(icon: Icons.person_outline, title: 'العملاء', onTap: () {}),
                _SidebarItem(icon: Icons.local_shipping, title: 'الموردون', onTap: () {}),
                _SidebarItem(icon: Icons.account_balance, title: 'المصروفات', onTap: () {}),
                _SidebarItem(icon: Icons.settings, title: 'الإعدادات', onTap: () {}),
              ],
            ),
          ),
          // Profile Area
          GlassContainer(
            padding: const EdgeInsets.all(16),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const CircleAvatar(
                    backgroundColor: Colors.white24,
                    child: Icon(Icons.person, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('مدير النظام', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                        Text('Administrator', style: TextStyle(color: Colors.white70, fontSize: 12)),
                      ],
                    ),
                  ),
                  Container(
                    width: 10,
                    height: 10,
                    decoration: const BoxDecoration(
                      color: Colors.greenAccent,
                      shape: BoxShape.circle,
                    ),
                  )
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final bool isActive;
  final VoidCallback onTap;

  const _SidebarItem({required this.icon, required this.title, this.isActive = false, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: isActive ? AppTheme.primary.withValues(alpha: 0.15) : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          leading: Icon(icon, color: isActive ? AppTheme.primary : AppTheme.textSecondary, size: 22),
          title: Text(
            title,
            style: TextStyle(
              color: isActive ? AppTheme.primary : AppTheme.textSecondary,
              fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
            ),
          ),
          onTap: onTap,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }
}

class _DashboardAppBar extends StatelessWidget {
  const _DashboardAppBar();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 70,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: const BoxDecoration(
        color: Colors.transparent,
      ),
      child: Row(
        children: [
          IconButton(icon: const Icon(Icons.menu), onPressed: () {}),
          const SizedBox(width: 16),
          // Search Bar
          Expanded(
            child: Container(
              height: 40,
              decoration: BoxDecoration(
                color: const Color(0xFFF5F5F5),
                borderRadius: BorderRadius.circular(8),
              ),
              child: TextField(
                decoration: InputDecoration(
                  hintText: 'بحث عن منتج، عميل، فاتورة...',
                  hintStyle: TextStyle(color: Colors.grey.shade500),
                  prefixIcon: Icon(Icons.search, color: Colors.grey.shade500),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          // Actions
          Stack(
            children: [
              IconButton(icon: const Icon(Icons.notifications_none), onPressed: () {}),
              Positioned(
                right: 8,
                top: 8,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(
                    color: AppTheme.primary,
                    shape: BoxShape.circle,
                  ),
                  child: const Text('8', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
          IconButton(icon: const Icon(Icons.dark_mode_outlined), onPressed: () {}),
          const SizedBox(width: 16),
          GlassContainer(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            color: const Color(0xFFF5F5F5),
            borderRadius: BorderRadius.circular(20),
            child: const Row(
              children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: AppTheme.primary,
                  child: Icon(Icons.person, color: Colors.white, size: 18),
                ),
                SizedBox(width: 8),
                Text('مدير النظام', style: TextStyle(fontWeight: FontWeight.bold)),
                Icon(Icons.keyboard_arrow_down, size: 18),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DashboardContent extends StatelessWidget {
  const _DashboardContent();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Icon(Icons.calendar_today, color: Colors.grey.shade600, size: 20),
                  const SizedBox(width: 12),
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('الأحد', style: TextStyle(fontWeight: FontWeight.bold)),
                      Text('19 مايو 2024', style: TextStyle(color: Colors.grey, fontSize: 12)),
                    ],
                  ),
                ],
              ),
            ),
            Flexible(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  const Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('مرحباً بك، مدير النظام', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis),
                        Text('إليك نظرة عامة على نشاط متجرك اليوم', style: TextStyle(color: Colors.grey), overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Text('👋', style: TextStyle(fontSize: 32)),
                ],
              ),
            )
          ],
        ),
        const SizedBox(height: 16),
        // ── خانتا البحث والإرجاع — تظهران جنباً إلى جنب في الداشبورد ──────
        Row(
          children: [
            Expanded(child: _ProductSearchCard()),
            const SizedBox(width: 12),
            Expanded(child: _ReturnProductCard()),
          ],
        ),
        const SizedBox(height: 20),
        // Quick Actions Row
        Row(
          children: [
            Expanded(child: _QuickActionCard(title: 'البيع', subtitle: 'شاشة البيع السريع', icon: Icons.shopping_cart, color: AppTheme.primary, onTap: () => context.push('/sales'))),
            const SizedBox(width: 16),
            Expanded(child: _QuickActionCard(title: 'المخزون', subtitle: 'إدارة المنتجات والمخزون', icon: Icons.inventory_2, color: AppTheme.secondary, onTap: () => context.push('/inventory'))),
            const SizedBox(width: 16),
            Expanded(child: _QuickActionCard(title: 'صندوق النقود', subtitle: 'إدارة الحركات النقدية', icon: Icons.account_balance_wallet, color: AppTheme.primary, onTap: () => context.push('/cashbox'))),
            const SizedBox(width: 16),
            Expanded(child: _QuickActionCard(title: 'الذكاء الاصطناعي', subtitle: 'المساعد الذكي', icon: Icons.smart_toy, color: AppTheme.secondary, onTap: () => context.push('/ai'))),
            const SizedBox(width: 16),
            Expanded(child: _QuickActionCard(title: 'التقارير', subtitle: 'التقارير والإحصائيات', icon: Icons.bar_chart, color: AppTheme.primary, onTap: () => context.push('/reports'))),
            const SizedBox(width: 16),
            Expanded(child: _QuickActionCard(title: 'الكريديات', subtitle: 'إدارة الحسابات المؤجلة', icon: Icons.people, color: AppTheme.secondary, onTap: () => context.push('/credit'))),
          ],
        ),
        const SizedBox(height: 24),
        // Stats Row
        Row(
          children: [
            Expanded(child: _StatCard(title: 'إجمالي المبيعات اليوم', value: '23,450.00 د.ج', icon: Icons.trending_up, color: AppTheme.primary, subtext: '+15.3% عن أمس', subtextColor: Colors.green)),
            const SizedBox(width: 16),
            Expanded(child: _StatCard(title: 'عدد الفواتير اليوم', value: '48', icon: Icons.receipt_long, color: AppTheme.secondary, subtext: '+8 فواتير عن أمس', subtextColor: Colors.green)),
            const SizedBox(width: 16),
            Expanded(child: _StatCard(title: 'المنتجات المنخفضة', value: '12', icon: Icons.warning_amber_rounded, color: AppTheme.primary, subtext: '12 تنبيه', subtextColor: Colors.red)),
            const SizedBox(width: 16),
            Expanded(child: _StatCard(title: 'قيمة صندوق النقود', value: '18,750.00 د.ج', icon: Icons.account_balance_wallet, color: AppTheme.primary, subtext: 'تحديث منذ 10 دقائق', subtextColor: Colors.grey)),
            const SizedBox(width: 16),
            Expanded(child: _StatCard(title: 'الحسابات المفتوحة', value: '7', icon: Icons.person, color: AppTheme.secondary, subtext: 'إجمالي العملاء', subtextColor: Colors.grey)),
          ],
        ),
        const SizedBox(height: 24),
        // Bottom Row (Charts and Lists)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Chart
            Expanded(
              flex: 1,
              child: Container(
                height: 350,
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('مبيعات آخر 7 أيام', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                        GlassContainer(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          borderColor: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(8),
                          child: const Row(
                            children: [
                              Text('آخر 7 أيام', style: TextStyle(fontSize: 12)),
                              Icon(Icons.keyboard_arrow_down, size: 16),
                            ],
                          ),
                        )
                      ],
                    ),
                    const SizedBox(height: 20),
                    Expanded(
                      child: LineChart(
                        LineChartData(
                          gridData: FlGridData(show: true, drawVerticalLine: false, horizontalInterval: 5000),
                          titlesData: FlTitlesData(
                            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                            bottomTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                getTitlesWidget: (value, meta) {
                                  const days = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
                                  if (value.toInt() >= 0 && value.toInt() < days.length) {
                                    return Text(days[value.toInt()], style: const TextStyle(fontSize: 10));
                                  }
                                  return const Text('');
                                },
                              ),
                            ),
                            leftTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: 40,
                                getTitlesWidget: (value, meta) {
                                  return Text('${value ~/ 1000}K', style: const TextStyle(fontSize: 10));
                                },
                              ),
                            ),
                          ),
                          borderData: FlBorderData(show: false),
                          minX: 0,
                          maxX: 6,
                          minY: 0,
                          maxY: 30000,
                          lineBarsData: [
                            LineChartBarData(
                              spots: const [
                                FlSpot(0, 15000),
                                FlSpot(1, 18000),
                                FlSpot(2, 21000),
                                FlSpot(3, 17000),
                                FlSpot(4, 13000),
                                FlSpot(5, 22000),
                                FlSpot(6, 23450),
                              ],
                              isCurved: false,
                              color: AppTheme.primary,
                              barWidth: 2,
                              dotData: const FlDotData(show: true),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 16),
            // Top Products
            Expanded(
              flex: 1,
              child: Container(
                height: 350,
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('أكثر المنتجات مبيعاً', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 16),
                    Expanded(
                      child: ListView(
                        children: const [
                          _TopProductItem(name: 'طرحة شيفون سادة', pcs: '125 قطعة', price: '2,950.00 د.ج', imageUrl: ''),
                          _TopProductItem(name: 'عباءة كريب تركي', pcs: '89 قطعة', price: '4,450.00 د.ج', imageUrl: ''),
                          _TopProductItem(name: 'طرحة حرير ديجيتال', pcs: '76 قطعة', price: '3,040.00 د.ج', imageUrl: ''),
                          _TopProductItem(name: 'عباءة مطرزة فاخرة', pcs: '65 قطعة', price: '6,500.00 د.ج', imageUrl: ''),
                          _TopProductItem(name: 'طرحة قطن ليكرا', pcs: '58 قطعة', price: '1,450.00 د.ج', imageUrl: ''),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () {},
                        style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary.withValues(alpha: 0.7)),
                        child: const Text('عرض جميع المنتجات'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 16),
            // Latest Invoices
            Expanded(
              flex: 1,
              child: Container(
                height: 350,
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('آخر الفواتير', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 16),
                    Expanded(
                      child: ListView(
                        children: [
                          _InvoiceItem(time: 'منذ 10 دقائق', id: '#INV-2024-00048', amount: '1,250.00 د.ج', status: 'نقدي', statusColor: Colors.green),
                          _InvoiceItem(time: 'منذ 25 دقيقة', id: '#INV-2024-00047', amount: '2,850.00 د.ج', status: 'بطاقة', statusColor: Colors.orange),
                          _InvoiceItem(time: 'منذ 45 دقيقة', id: '#INV-2024-00046', amount: '650.00 د.ج', status: 'كريدي', statusColor: Colors.grey),
                          _InvoiceItem(time: 'منذ ساعة', id: '#INV-2024-00045', amount: '3,450.00 د.ج', status: 'نقدي', statusColor: Colors.green),
                          _InvoiceItem(time: 'منذ ساعة', id: '#INV-2024-00044', amount: '1,980.00 د.ج', status: 'تحويل', statusColor: Colors.blue),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () {},
                        style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary.withValues(alpha: 0.7)),
                        child: const Text('عرض جميع الفواتير'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ─── Mobile Dashboard ────────────────────────────────────────────────────────

class _MobileDashboard extends StatelessWidget {
  const _MobileDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: const AppNavigationDrawer(),
      appBar: AppBar(
        title: const Text('لوحة التحكم'),
        centerTitle: true,
        leading: Builder(
          builder: (context) => IconButton(
            icon: const Icon(Icons.menu),
            onPressed: () => Scaffold.of(context).openDrawer(),
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('مرحباً، مدير النظام 👋', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const Text('إليك ملخص اليوم', style: TextStyle(color: Colors.grey)),
            const SizedBox(height: 16),
            SizedBox(
              height: 120,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  _MobileStatCard(title: 'المبيعات', value: '23,450 د.ج', icon: Icons.trending_up, color: AppTheme.primary, subtext: '+15.3%', subtextColor: Colors.green),
                  const SizedBox(width: 12),
                  _MobileStatCard(title: 'الفواتير', value: '48', icon: Icons.receipt_long, color: AppTheme.secondary, subtext: '+8 عن أمس', subtextColor: Colors.green),
                  const SizedBox(width: 12),
                  _MobileStatCard(title: 'الصندوق', value: '18,750 د.ج', icon: Icons.account_balance_wallet, color: AppTheme.primary, subtext: 'محدّث', subtextColor: Colors.grey),
                  const SizedBox(width: 12),
                  _MobileStatCard(title: 'تنبيهات', value: '12', icon: Icons.warning_amber, color: Colors.orange, subtext: 'مخزون منخفض', subtextColor: Colors.red),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // ── خانتا البحث والإرجاع ──────────────────────────────────────
            Row(
              children: [
                Expanded(child: _ProductSearchCard()),
                const SizedBox(width: 10),
                Expanded(child: _ReturnProductCard()),
              ],
            ),
            const SizedBox(height: 20),
            const Text('الإجراءات السريعة', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 3,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              children: [
                _QuickActionCard(title: 'البيع', subtitle: 'شاشة البيع', icon: Icons.shopping_cart, color: AppTheme.primary, onTap: () => context.push('/sales')),
                _QuickActionCard(title: 'المخزون', subtitle: 'المنتجات', icon: Icons.inventory_2, color: AppTheme.secondary, onTap: () => context.push('/inventory')),
                _QuickActionCard(title: 'الصندوق', subtitle: 'النقود', icon: Icons.account_balance_wallet, color: AppTheme.primary, onTap: () => context.push('/cashbox')),
                _QuickActionCard(title: 'التقارير', subtitle: 'الإحصائيات', icon: Icons.bar_chart, color: AppTheme.secondary, onTap: () => context.push('/reports')),
                _QuickActionCard(title: 'الكريديات', subtitle: 'الحسابات', icon: Icons.people, color: AppTheme.primary, onTap: () => context.push('/credit')),
                _QuickActionCard(title: 'الذكاء', subtitle: 'المساعد', icon: Icons.smart_toy, color: AppTheme.secondary, onTap: () => context.push('/ai')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Shared Widgets ──────────────────────────────────────────────────────────

class _StatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final String subtext;
  final Color subtextColor;

  const _StatCard({required this.title, required this.value, required this.icon, required this.color, required this.subtext, required this.subtextColor});

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(child: Text(title, style: const TextStyle(color: Colors.grey, fontSize: 13), overflow: TextOverflow.ellipsis)),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis),
          const SizedBox(height: 4),
          Text(subtext, style: TextStyle(color: subtextColor, fontSize: 12, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

class _QuickActionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _QuickActionCard({required this.title, required this.subtitle, required this.icon, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 8),
          child: Column(
            children: [
              Container(
                width: 48, height: 48,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12)
                ),
                child: Icon(icon, color: color, size: 24),
              ),
              const SizedBox(height: 12),
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 4),
              Text(subtitle, style: const TextStyle(color: Colors.grey, fontSize: 11), textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}

class _MobileStatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final String subtext;
  final Color subtextColor;

  const _MobileStatCard({required this.title, required this.value, required this.icon, required this.color, required this.subtext, required this.subtextColor});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 120,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 8, spreadRadius: 1),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(title, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey), overflow: TextOverflow.ellipsis),
          const SizedBox(height: 8),
          CircleAvatar(
            radius: 18,
            backgroundColor: color,
            child: Icon(icon, color: Colors.white, size: 20),
          ),
          const SizedBox(height: 12),
          Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(subtext, style: TextStyle(color: subtextColor, fontSize: 9, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

class _TopProductItem extends StatelessWidget {
  final String name;
  final String pcs;
  final String price;
  final String imageUrl;

  const _TopProductItem({required this.name, required this.pcs, required this.price, required this.imageUrl});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 40, height: 40,
            decoration: BoxDecoration(
              color: AppTheme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.inventory_2, color: AppTheme.primary, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13), overflow: TextOverflow.ellipsis),
                Text(pcs, style: const TextStyle(color: Colors.grey, fontSize: 11)),
              ],
            ),
          ),
          Text(price, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
        ],
      ),
    );
  }
}

class _InvoiceItem extends StatelessWidget {
  final String time;
  final String id;
  final String amount;
  final String status;
  final Color statusColor;

  const _InvoiceItem({
    required this.time,
    required this.id,
    required this.amount,
    required this.status,
    required this.statusColor,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(id, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                Text(time, style: const TextStyle(color: Colors.grey, fontSize: 11)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(amount, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(status, style: TextStyle(color: statusColor, fontSize: 11, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── خانتا البحث والإرجاع ────────────────────────────────────────────────────

/// خانة بحث تنقل إلى [ProductHistoryScreen] — تظهر في الداشبورد (موبايل + ديسكتوب).
class _ProductSearchCard extends StatelessWidget {
  const _ProductSearchCard();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      elevation: 1.5,
      shadowColor: Colors.black26,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const ProductHistoryScreen()),
        ),
        child: Container(
          height: 60,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
                color: const Color(0xFFA2829F).withValues(alpha: 0.35)),
          ),
          child: Row(
            children: [
              const Icon(Icons.manage_search,
                  color: Color(0xFFA2829F), size: 28),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'ابحث عن منتج في كل السجل',
                      style: TextStyle(
                          fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      'بالباركود أو الكاميرا أو الاسم — كل الأوقات',
                      style: TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_left,
                  color: Colors.grey.shade400, size: 26),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── خانة إرجاع منتج ──────────────────────────────────────────────────────────

/// خانة الإرجاع تنقل إلى [ProductHistoryScreen] — تظهر في الداشبورد
/// كخانة مستقلة تماماً بجانب خانة البحث.
class _ReturnProductCard extends StatelessWidget {
  const _ReturnProductCard();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      elevation: 1.5,
      shadowColor: Colors.black26,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const ProductHistoryScreen()),
        ),
        child: Container(
          height: 60,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
                color: Colors.orange.withValues(alpha: 0.45)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.assignment_return_outlined,
                    color: Colors.orange, size: 22),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'إرجاع منتج',
                      style: TextStyle(
                          fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      'ابحث عن الفاتورة ثم أرجع المنتج أو استبدله',
                      style: TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_left,
                  color: Colors.grey.shade400, size: 26),
            ],
          ),
        ),
      ),
    );
  }
}
