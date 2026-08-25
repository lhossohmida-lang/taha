import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/auth_repository.dart';
import '../providers/auth_provider.dart';

/// تظهر للعامل الذي لم يُمنح أي قسم.
///
/// وجودها ضروري: بدونها كان الموجّه يرسله إلى صفحة الدخول، وصفحة الدخول
/// ترسله إلى نقطة البيع لأنه مسجّل دخوله فعلاً، فيدور بلا نهاية ويبدو
/// كأن حسابه لا يعمل.
class NoAccessScreen extends ConsumerWidget {
  const NoAccessScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider).value;

    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_person_outlined,
                    size: 78, color: Color(0xFFA2829F)),
                const SizedBox(height: 18),
                Text(
                  user == null
                      ? 'جارٍ تحميل الحساب...'
                      : 'مرحباً ${user.name}',
                  style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF4A3546)),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                const Text(
                  'دخولك تمّ بنجاح، لكن لم يُمنح حسابك أي قسم بعد.\n'
                  'اطلب من صاحب المحل فتح الأقسام التي تحتاجها من '
                  '«الخدام ← صلاحيات».',
                  style: TextStyle(fontSize: 14, color: Color(0xFF7A6B76)),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 26),
                OutlinedButton.icon(
                  icon: const Icon(Icons.logout, color: Colors.red),
                  label: const Text('تسجيل الخروج',
                      style: TextStyle(color: Colors.red)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.red),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 12),
                  ),
                  onPressed: () =>
                      ref.read(authRepositoryProvider).signOut(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
