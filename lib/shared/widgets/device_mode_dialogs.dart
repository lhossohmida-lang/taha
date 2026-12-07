import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/settings/data/settings_repository.dart';
import '../services/device_mode.dart';

/// تحويل هذا الجهاز إلى كاشير محدود (من الإعدادات).
Future<void> showEnableCashierDialog(BuildContext context, WidgetRef ref) async {
  final selected = <String>{'/sales'};

  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDlg) => AlertDialog(
        title: const Text('كاشير محدود على هذا الجهاز'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'لن تظهر هنا إلا الأقسام المحدّدة. للرجوع يلزم الرمز السرّي '
                'أو كلمة مرور الحساب.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              for (final e in kCashierScreens.entries)
                CheckboxListTile(
                  title: Text(e.value),
                  value: selected.contains(e.key),
                  onChanged: e.key == '/sales'
                      ? null
                      : (v) => setDlg(() => v == true
                          ? selected.add(e.key)
                          : selected.remove(e.key)),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('تفعيل')),
        ],
      ),
    ),
  );

  if (ok != true) return;
  await ref
      .read(deviceModeProvider.notifier)
      .set(DeviceMode(isCashier: true, screens: selected.toList()));
}

/// إنهاء وضع الكاشير: بالرمز السرّي للمحل إن وُجد، وإلا بكلمة مرور الحساب.
Future<void> showDisableCashierDialog(
    BuildContext context, WidgetRef ref) async {
  final settings = await ref.read(settingsRepositoryProvider).watch().first;
  if (!context.mounted) return;

  final controller = TextEditingController();
  final secret = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('إنهاء وضع الكاشير'),
      content: TextField(
        controller: controller,
        autofocus: true,
        obscureText: true,
        decoration: InputDecoration(
          labelText: settings.isLocked ? 'الرمز السرّي' : 'كلمة مرور الحساب',
        ),
        onSubmitted: (v) => Navigator.pop(ctx, v),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
        ElevatedButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('تأكيد')),
      ],
    ),
  );
  if (secret == null || secret.isEmpty) return;

  var valid = false;
  if (settings.isLocked) {
    valid = hashPin(secret) == settings.pinHash;
  } else {
    final user = FirebaseAuth.instance.currentUser;
    if (user?.email != null) {
      try {
        await user!.reauthenticateWithCredential(
            EmailAuthProvider.credential(email: user.email!, password: secret));
        valid = true;
      } on FirebaseAuthException {
        valid = false;
      }
    }
  }

  if (valid) {
    await ref.read(deviceModeProvider.notifier).set(const DeviceMode());
  } else if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('غير صحيح'), backgroundColor: Colors.red));
  }
}
