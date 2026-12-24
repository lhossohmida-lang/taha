import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import '../../features/auth/data/auth_repository.dart';
import '../../features/orders/presentation/providers/orders_provider.dart';
import '../../features/reports/presentation/screens/product_history_screen.dart';
import '../services/device_mode.dart';
import 'device_mode_dialogs.dart';
import 'account_pending.dart';

class AppNavigationDrawer extends ConsumerWidget {
  const AppNavigationDrawer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final location = GoRouterState.of(context).uri.toString();
    final userAsync = ref.watch(currentUserProvider);

    final user = userAsync.value;

    if (user == null) {
      return Drawer(
        child: AccountPending(
          loading: userAsync.isLoading,
          error: userAsync.hasError ? '${userAsync.error}' : null,
          email: FirebaseAuth.instance.currentUser?.email,
          onRetry: () => ref.invalidate(currentUserProvider),
          onSignOut: () {
            Navigator.pop(context);
            ref.read(authRepositoryProvider).signOut();
          },
        ),
      );
    }

    final isAdmin = user.isAdmin;
    final allowed = user.allowedScreens;

    bool canSee(String route) {
      if (isAdmin) return true;
      return allowed.any((r) => route.startsWith(r));
    }

    return Drawer(
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                Container(
                  color: Theme.of(context).colorScheme.primary,
                  padding: EdgeInsets.only(
                    top: MediaQuery.of(context).padding.top + 24,
                    bottom: 16,
                    left: 16,
                    right: 16,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Image.asset(
                          'assets/images/logo_bg2.png',
                          height: 80,
                          errorBuilder: (context, error, stackTrace) =>
                              const Icon(
                                Icons.storefront,
                                size: 64,
                                color: Colors.white,
                              ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Taha Boutique',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        user.name,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
                if (isAdmin)
                  _DrawerItem(
                    icon: Icons.manage_accounts,
                    title: 'الخدام',
                    isSelected: location.startsWith('/employees'),
                    onTap: () {
                      Navigator.pop(context);
                      context.go('/employees');
                    },
                  ),
                if (canSee('/sales'))
                  _DrawerItem(
                    icon: Icons.shopping_cart,
                    title: 'البيع',
                    isSelected: location == '/sales',
                    onTap: () {
                      Navigator.pop(context);
                      context.go('/sales');
                    },
                  ),
                // من يبيع يدخل القرعة أصلاً من زرّها في نقطة البيع.
                if (canSee('/sales'))
                  _DrawerItem(
                    icon: Icons.card_giftcard,
                    title: 'طومبولة',
                    isSelected: location == '/sales/lottery',
                    onTap: () {
                      Navigator.pop(context);
                      context.go('/sales/lottery');
                    },
                  ),
                if (canSee('/sales'))
                  _DrawerItem(
                    icon: Icons.assignment_return_outlined,
                    title: 'إرجاع منتج',
                    isSelected: false,
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const ProductHistoryScreen(),
                        ),
                      );
                    },
                  ),
                if (canSee('/inventory'))
                  _DrawerItem(
                    icon: Icons.inventory_2,
                    title: 'المخزون',
                    isSelected: location.startsWith('/inventory'),
                    onTap: () {
                      Navigator.pop(context);
                      context.go('/inventory');
                    },
                  ),
                if (canSee('/inventory'))
                  _DrawerItem(
                    icon: Icons.lock_outline,
                    title: 'المخزون الخاص',
                    isSelected: location.startsWith('/inventory/special'),
                    onTap: () {
                      Navigator.pop(context);
                      context.go('/inventory/special');
                    },
                  ),
                if (canSee('/inventory'))
                  _DrawerItem(
                    icon: Icons.shopping_bag_outlined,
                    title: 'المخزون الإلكتروني',
                    isSelected: location.startsWith('/inventory/online'),
                    onTap: () {
                      Navigator.pop(context);
                      context.go('/inventory/online');
                    },
                  ),
                if (canSee('/orders'))
                  _DrawerItem(
                    icon: Icons.shopping_bag,
                    title: 'الطلبات',
                    isSelected: location.startsWith('/orders'),
                    badgeCount: ref.watch(pendingOrdersCountProvider),
                    onTap: () {
                      Navigator.pop(context);
                      context.go('/orders');
                    },
                  ),
                // «الزبائن» مخفي بطلب صاحب المحل — البيانات تبقى محفوظة
                // ويمكن إعادته بإزالة هذا التعليق.
                if (canSee('/credit'))
                  _DrawerItem(
                    icon: Icons.people,
                    title: 'الكريديات',
                    isSelected: location == '/credit',
                    onTap: () {
                      Navigator.pop(context);
                      context.go('/credit');
                    },
                  ),
                if (canSee('/reservations'))
                  _DrawerItem(
                    icon: Icons.bookmark_border,
                    title: 'الفارسمون',
                    isSelected: location == '/reservations',
                    onTap: () {
                      Navigator.pop(context);
                      context.go('/reservations');
                    },
                  ),
                // «لكاس» أُدمج داخل التقارير — أزرار الإيداع والسحب هناك.
                if (canSee('/reports'))
                  _DrawerItem(
                    icon: Icons.bar_chart,
                    title: 'لاروسات',
                    isSelected: location == '/reports',
                    onTap: () {
                      Navigator.pop(context);
                      context.go('/reports');
                    },
                  ),
                if (isAdmin)
                  _DrawerItem(
                    icon: Icons.account_balance,
                    title: 'رأس المال',
                    isSelected: location.startsWith('/capital'),
                    onTap: () {
                      Navigator.pop(context);
                      context.go('/capital');
                    },
                  ),
                if (isAdmin)
                  _DrawerItem(
                    icon: Icons.receipt_long,
                    title: 'المصروف',
                    isSelected: location.startsWith('/expenses'),
                    onTap: () {
                      Navigator.pop(context);
                      context.go('/expenses');
                    },
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (canSee('/settings'))
            _DrawerItem(
              icon: Icons.settings,
              title: 'الإعدادات',
              isSelected: location.startsWith('/settings'),
              onTap: () {
                Navigator.pop(context);
                context.go('/settings');
              },
            ),
          if (ref.watch(deviceModeProvider).isCashier)
            _DrawerItem(
              icon: Icons.lock_open,
              title: 'إنهاء وضع الكاشير',
              isSelected: false,
              onTap: () => showDisableCashierDialog(context, ref),
            ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.logout, color: Colors.red),
            title: const Text(
              'تسجيل الخروج',
              style: TextStyle(color: Colors.red),
            ),
            onTap: () async {
              Navigator.pop(context);
              await ref.read(authRepositoryProvider).signOut();
            },
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _DrawerItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final bool isSelected;
  final VoidCallback onTap;

  /// شارة عدد (مثل الطلبات بانتظار التأكيد). لا تظهر إذا كانت صفراً.
  final int badgeCount;

  const _DrawerItem({
    required this.icon,
    required this.title,
    required this.isSelected,
    required this.onTap,
    this.badgeCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(
        icon,
        color: isSelected
            ? Theme.of(context).colorScheme.primary
            : Colors.grey[700],
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: isSelected
                    ? Theme.of(context).colorScheme.primary
                    : Colors.black87,
              ),
            ),
          ),
          if (badgeCount > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.orange,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$badgeCount',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
      selected: isSelected,
      selectedTileColor: Theme.of(
        context,
      ).colorScheme.primaryContainer.withOpacity(0.3),
      onTap: onTap,
    );
  }
}
