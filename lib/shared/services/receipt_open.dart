import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/router/app_router.dart';
import '../../features/auth/domain/models/user_model.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import '../../features/reports/presentation/screens/product_history_screen.dart';
import 'badge_scan.dart';
import 'receipt_lookup.dart';

bool canOpenRoute(UserModel? user, String route) =>
    user == null ||
    user.isAdmin ||
    user.allowedScreens.any((allowed) => route.startsWith(allowed));

void _say(String text, Color color) {
  appMessengerKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), backgroundColor: color));
}

/// يفتح المكان المناسب لوصل مُسح من أي شاشة: المرتجعات، الكريدي، الفارسمون.
Future<void> openReceipt(WidgetRef ref, String prefix) async {
  // تُقرأ قبل أي انتظار: الشاشة التي مسحت قد تُغلق أثناء البحث.
  final storeId = ref.read(storeIdProvider);
  if (storeId == null || storeId.isEmpty) return;
  final router = ref.read(appRouterProvider);
  final user = ref.read(currentUserProvider).value;

  final ReceiptHit? hit;
  try {
    hit = await findReceipt(storeId, prefix);
  } catch (e) {
    _say('تعذّر البحث عن الوصل: $e', Colors.red);
    return;
  }
  if (hit == null) {
    _say('لا توجد فاتورة لهذا الوصل (ربما حُذفت)', Colors.orange);
    return;
  }
  if (!canOpenRoute(user, hit.route)) {
    _say('حسابك لا يملك صلاحية فتح هذا القسم', Colors.orange);
    return;
  }

  final navigator = router.routerDelegate.navigatorKey.currentState;
  if (navigator == null) return;
  // نغلق النوافذ المفتوحة (وبطاقة وصل سابق) دون المساس بصفحات الأقسام.
  navigator.popUntil((route) => route.isFirst || route.settings is Page);

  if (hit.kind == ReceiptKind.sale) {
    final id = hit.id;
    navigator.push(MaterialPageRoute<void>(
      builder: (_) => ProductHistoryScreen(saleId: id),
    ));
    return;
  }
  // n يجعل مسح نفس الوصل مرّة ثانية يعيد إظهاره.
  router.go(Uri(path: hit.route, queryParameters: {
    'receipt': hit.id,
    'n': '${DateTime.now().millisecondsSinceEpoch}',
  }).toString());
}
