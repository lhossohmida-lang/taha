import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../data/auth_repository.dart';
import '../../domain/models/user_model.dart';
import '../../../../shared/services/device_mode.dart';

final authStateProvider = StreamProvider<User?>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges;
});

final currentUserProvider = StreamProvider<UserModel?>((ref) {
  final authState = ref.watch(authStateProvider);
  final repo = ref.watch(authRepositoryProvider);
  // حاسوب الكاشير: نفس الحساب بصلاحيات محدودة.
  final mode = ref.watch(deviceModeProvider);

  return authState.when(
    data: (user) {
      if (user != null) {
        return repo
            .streamUserData(user.uid)
            .map((u) => u == null ? null : mode.restrict(u));
      }
      return Stream.value(null);
    },
    loading: () => Stream.value(null),
    error: (_, __) => Stream.value(null),
  );
});

// A convenient provider to check if the user is an admin
final isAdminProvider = Provider<bool>((ref) {
  final user = ref.watch(currentUserProvider).value;
  return user?.isAdmin ?? false;
});

/// يوفر storeId الخاص بالجلسة الحالية.
/// - Admin: storeId = uid الخاص به
/// - Employee: storeId = uid الأدمن الذي أنشأه
/// - غير مسجّل: null
final storeIdProvider = Provider<String?>((ref) {
  final userAsync = ref.watch(currentUserProvider);
  return userAsync.when(
    data: (user) => user?.storeId,
    loading: () => null,
    error: (_, __) => null,
  );
});
