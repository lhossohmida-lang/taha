import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../features/inventory/presentation/screens/inventory_screen.dart';
import '../../features/inventory/presentation/screens/special_stock_screen.dart';
import '../../features/inventory/presentation/screens/online_stock_screen.dart';
import '../../features/inventory/presentation/screens/barcode_repair_screen.dart';
import '../../features/inventory/presentation/screens/add_product_screen.dart';
import '../../features/inventory/presentation/screens/image_migration_screen.dart';
import '../../features/inventory/domain/models/product_model.dart';
import '../../features/sales/presentation/screens/sales_screen.dart';
import '../../features/lottery/presentation/screens/lottery_screen.dart';
import '../../features/cashbox/presentation/screens/cashbox_screen.dart';
import '../../features/credit/presentation/screens/credit_accounts_screen.dart';
import '../../features/reports/presentation/screens/reports_screen.dart';
import '../../features/reports/presentation/screens/capital_screen.dart';
import '../../features/reservations/presentation/screens/reservations_screen.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/no_access_screen.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import '../../features/employees/presentation/screens/employees_screen.dart';
import '../../features/employees/presentation/screens/employee_details_screen.dart';
import '../../features/auth/domain/models/user_model.dart';
import '../../features/expenses/presentation/screens/expenses_screen.dart';
import '../../features/expenses/presentation/screens/expense_details_screen.dart';
import '../../features/expenses/domain/models/expense_account_model.dart';
import '../../features/customers/presentation/screens/customers_screen.dart';
import '../../features/customers/presentation/screens/customer_details_screen.dart';
import '../../features/customers/domain/models/customer_model.dart';
import '../../features/orders/presentation/screens/orders_screen.dart';
import '../../features/orders/presentation/screens/order_details_screen.dart';
import '../../features/settings/presentation/screens/settings_screen.dart';
import '../../features/settings/presentation/widgets/pin_gate.dart';

class RouterNotifier extends ChangeNotifier {
  final Ref _ref;
  RouterNotifier(this._ref) {
    _ref.listen(authStateProvider, (_, __) => notifyListeners());
    _ref.listen(currentUserProvider, (_, __) => notifyListeners());
  }
}

final routerNotifierProvider = Provider<RouterNotifier>((ref) {
  return RouterNotifier(ref);
});

final appRouterProvider = Provider<GoRouter>((ref) {
  final notifier = ref.read(routerNotifierProvider);

  return GoRouter(
    initialLocation: '/sales',
    refreshListenable: notifier,
    redirect: (context, state) {
      final authState = ref.read(authStateProvider);
      final userState = ref.read(currentUserProvider);

      // Use FirebaseAuth synchronously to avoid stream race conditions on login
      final isLoggedIn = FirebaseAuth.instance.currentUser != null;
      final isLoggingIn = state.matchedLocation == '/login';

      if (!isLoggedIn && !isLoggingIn) return '/login';
      
      // If we are logged in and on the login page, redirect immediately 
      // without waiting for the user data to finish loading.
      if (isLoggedIn && isLoggingIn) {
        return '/sales';
      }

      // Do not block on isAuthLoading here. If Firestore is offline or empty cache, 
      // userState.isLoading could block navigation indefinitely.

      // RBAC Check for employees
      final user = userState.value;
      if (user != null && !user.isAdmin) {
        if (state.matchedLocation.startsWith('/employees')) return '/sales';
        
        final allowed = user.allowedScreens;
        final currentRoute = state.matchedLocation;
        
        bool hasAccess = allowed.any((route) => currentRoute.startsWith(route));

        // عامل بلا أي صلاحية: نعرض له شاشة تشرح الحال.
        //
        // كان يُعاد توجيهه إلى /login، وهناك يقول الشرط أعلاه «مسجّل دخوله
        // وفي صفحة الدخول ⇒ اذهب إلى /sales»، فيرتدّ بلا نهاية ويبدو كأن
        // الحساب لا يستطيع الدخول أصلاً. هذا كان سبب عطل دخول العمال.
        if (allowed.isEmpty) {
          return currentRoute == '/no-access' ? null : '/no-access';
        }

        if (!hasAccess && currentRoute != '/login') {
          return allowed.first;
        }
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/no-access',
        builder: (context, state) => const NoAccessScreen(),
      ),
      GoRoute(
        path: '/employees',
        builder: (context, state) => const EmployeesScreen(),
      ),
      GoRoute(
        path: '/employees/:id',
        builder: (context, state) {
          final employee = state.extra as UserModel;
          return EmployeeDetailsScreen(employee: employee);
        },
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) =>
            const PinGate(sectionName: 'الإعدادات', child: SettingsScreen()),
      ),
      GoRoute(
        path: '/inventory',
        builder: (context, state) =>
            const PinGate(sectionName: 'المخزون', child: InventoryScreen()),
      ),
      GoRoute(
        path: '/inventory/add',
        builder: (context, state) => const AddProductScreen(),
      ),
      GoRoute(
        path: '/capital',
        builder: (context, state) =>
            const PinGate(sectionName: 'رأس المال', child: CapitalScreen()),
      ),
      GoRoute(
        path: '/inventory/barcode-repair',
        builder: (context, state) => const BarcodeRepairScreen(),
      ),
      GoRoute(
        path: '/inventory/online',
        builder: (context, state) => const PinGate(
            sectionName: 'المخزون الإلكتروني', child: OnlineStockScreen()),
      ),
      GoRoute(
        path: '/inventory/special',
        builder: (context, state) => const PinGate(
            sectionName: 'المخزون الخاص', child: SpecialStockScreen()),
      ),
      GoRoute(
        path: '/inventory/migrate-images',
        builder: (context, state) => const ImageMigrationScreen(),
      ),
      GoRoute(
        path: '/inventory/edit',
        builder: (context, state) {
          final product = state.extra as Product?;
          return AddProductScreen(product: product);
        },
      ),
      GoRoute(
        path: '/sales',
        builder: (context, state) => const SalesScreen(),
      ),
      // تحت /sales: صلاحيتها هي صلاحية البيع نفسها.
      GoRoute(
        path: '/sales/lottery',
        builder: (context, state) => const LotteryScreen(asSection: true),
      ),
      GoRoute(
        path: '/cashbox',
        builder: (context, state) => const CashboxScreen(),
      ),
      GoRoute(
        path: '/credit',
        builder: (context, state) => CreditAccountsScreen(
          key: ValueKey(state.uri.toString()),
          receiptId: state.uri.queryParameters['receipt'],
        ),
      ),
      GoRoute(
        path: '/orders',
        builder: (context, state) => const OrdersScreen(),
      ),
      GoRoute(
        path: '/orders/:id',
        builder: (context, state) =>
            OrderDetailsScreen(orderId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/customers',
        builder: (context, state) => const CustomersScreen(),
      ),
      GoRoute(
        path: '/customers/:id',
        builder: (context, state) {
          final customer = state.extra as Customer;
          return CustomerDetailsScreen(customer: customer);
        },
      ),
      GoRoute(
        path: '/reservations',
        builder: (context, state) => ReservationsScreen(
          key: ValueKey(state.uri.toString()),
          receiptId: state.uri.queryParameters['receipt'],
        ),
      ),
      GoRoute(
        path: '/reports',
        builder: (context, state) =>
            const PinGate(sectionName: 'التقارير', child: ReportsScreen()),
      ),
      GoRoute(
        path: '/expenses',
        builder: (context, state) => const ExpensesScreen(),
      ),
      GoRoute(
        path: '/expenses/:id',
        builder: (context, state) {
          final account = state.extra as ExpenseAccount;
          return ExpenseDetailsScreen(account: account);
        },
      ),
    ],
  );
});

