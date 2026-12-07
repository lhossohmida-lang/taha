import 'package:flutter/material.dart';
import '../../../../shared/services/device_mode.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../data/auth_repository.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _cashierDevice = false;

  void _login() async {
    if (_emailController.text.isEmpty || _passwordController.text.isEmpty) return;
    
    setState(() => _isLoading = true);
    try {
      await ref.read(authRepositoryProvider).signIn(
        _emailController.text.trim(),
        _passwordController.text.trim(),
      );
      // التأشير يفعّل الوضع فقط ولا يلغيه: الإلغاء يلزمه الرمز.
      if (_cashierDevice) {
        await ref
            .read(deviceModeProvider.notifier)
            .set(const DeviceMode(isCashier: true));
      }
      // Force navigation if GoRouter listener is delayed on new devices
      if (mounted) {
        context.go('/sales');
      }
    } catch (e) {
      if (mounted) {
        String errorMsg = e.toString();
        if (errorMsg.contains('network-request-failed')) {
          errorMsg = 'لا يوجد اتصال بالإنترنت. يرجى التحقق من الشبكة.';
        } else if (errorMsg.contains('invalid-credential') || errorMsg.contains('wrong-password') || errorMsg.contains('user-not-found')) {
          errorMsg = 'البريد الإلكتروني أو كلمة المرور غير صحيحة.';
        }
        
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('خطأ في تسجيل الدخول', textAlign: TextAlign.right),
            content: Text(errorMsg, textAlign: TextAlign.right),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('حسناً'),
              ),
            ],
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEEF2F8),
      resizeToAvoidBottomInset: true,
      body: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/images/logo_bg2.png'),
            fit: BoxFit.cover,
            opacity: 0.1,
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: 24,
              vertical: MediaQuery.of(context).viewInsets.bottom > 0 ? 8 : 24,
            ),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 400),
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 20,
                    offset: const Offset(0, 10),
                  )
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset('assets/images/logo_bg2.png', height: 80),
                  const SizedBox(height: 16),
                  const Icon(Icons.storefront, size: 64, color: Color(0xFF0A84FF)),
                  const SizedBox(height: 16),
                  const Text('تسجيل الدخول', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 32),
                  TextField(
                    controller: _emailController,
                    decoration: InputDecoration(
                      labelText: 'البريد الإلكتروني',
                      prefixIcon: const Icon(Icons.email),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    keyboardType: TextInputType.emailAddress,
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _passwordController,
                    decoration: InputDecoration(
                      labelText: 'كلمة المرور',
                      prefixIcon: const Icon(Icons.lock),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    obscureText: true,
                    onSubmitted: (_) => _login(),
                  ),
                  CheckboxListTile(
                    value: _cashierDevice,
                    onChanged: (v) =>
                        setState(() => _cashierDevice = v ?? false),
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text('هذا حاسوب بيع ثانٍ (صلاحيات محدودة)',
                        style: TextStyle(fontSize: 13)),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : _login,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0A84FF),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: _isLoading 
                        ? const CircularProgressIndicator(color: Colors.white)
                        : const Text('دخول', style: TextStyle(color: Colors.white, fontSize: 16)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
