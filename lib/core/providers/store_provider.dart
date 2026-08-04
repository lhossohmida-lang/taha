import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';

/// يوفر storeId الخاص بالجلسة الحالية.
/// - إذا كان المستخدم Admin: storeId = uid الخاص به.
/// - إذا كان الموظف: storeId = القيمة المخزّنة في ملفه (storeId الأدمن الذي أضافه).
/// - إذا لم يكن هناك مستخدم مسجّل الدخول: ترجع null.
final storeIdProvider = Provider<String?>((ref) {
  final userAsync = ref.watch(currentUserProvider);
  return userAsync.when(
    data: (user) {
      if (user == null) return null;
      // Admin: storeId = uid الخاص به
      // Employee: storeId مخزَّن في حقل storeId بملفه
      return user.storeId;
    },
    loading: () => null,
    error: (_, __) => null,
  );
});
