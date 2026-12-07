import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/constants/app_constants.dart';
import 'update_card.dart';

/// شاشة فتح التطبيق — تظهر مع كل تشغيل من أيقونة سطح المكتب.
///
/// ليست بديلاً عن حساب Firebase ولا عن الرمز السرّي للأقسام؛ غرضها منع
/// من يجلس أمام الحاسوب من رؤية واجهة المحل أصلاً.
class AppLockScreen extends StatefulWidget {
  final VoidCallback onUnlocked;

  const AppLockScreen({super.key, required this.onUnlocked});

  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends State<AppLockScreen> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  String? _error;

  @override
  void initState() {
    super.initState();
    // التركيز فوراً ليكتب صاحب المحل الكلمة ويضغط Enter بلا فأرة.
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit() {
    if (_controller.text.trim() == AppConstants.appPassword) {
      widget.onUnlocked();
      return;
    }
    setState(() => _error = 'كلمة السر غير صحيحة');
    _controller.clear();
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFDF7FA),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  'assets/images/logo_bg2.png',
                  height: 120,
                  errorBuilder: (_, __, ___) => const Icon(Icons.storefront,
                      size: 90, color: Color(0xFFA2829F)),
                ),
                const SizedBox(height: 18),
                const Text(
                  AppConstants.storeDisplayName,
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF4A3546)),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 26),
                TextField(
                  controller: _controller,
                  focusNode: _focus,
                  obscureText: true,
                  autofocus: true,
                  style: const TextStyle(color: Color(0xFF4A3546), fontSize: 18),
                  textAlign: TextAlign.center,
                  decoration: InputDecoration(
                    labelText: 'كلمة سر فتح التطبيق',
                    labelStyle: const TextStyle(color: Color(0xFF7A6B76)),
                    errorText: _error,
                    filled: true,
                    fillColor: Colors.white,
                    prefixIcon: const Icon(Icons.lock_outline,
                        color: Color(0xFFA2829F)),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  onSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFA2829F),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: const Icon(Icons.login),
                    label: const Text('فتح',
                        style: TextStyle(
                            fontSize: 17, fontWeight: FontWeight.bold)),
                    onPressed: _submit,
                  ),
                ),
                const UpdateCard(),
                const SizedBox(height: 12),
                TextButton.icon(
                  icon: const Icon(Icons.close, size: 18, color: Colors.grey),
                  label: const Text('إغلاق التطبيق',
                      style: TextStyle(color: Colors.grey)),
                  onPressed: () => SystemNavigator.pop(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
