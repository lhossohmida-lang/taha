import 'dart:async';

import 'package:flutter/material.dart';

/// ما تعرضه القائمة الجانبية حين لا تتوفّر بيانات الحساب.
///
/// مؤشّر دوران بلا نهاية يترك صاحب المحل عالقاً: لا يعرف السبب ولا يجد زر
/// الخروج. بعد [patience] نقول ما الحال ونعطيه المخرج.
class AccountPending extends StatefulWidget {
  /// ما زال الطلب جارياً (اتصال بطيء) أم انتهى بلا بيانات.
  final bool loading;
  final String? error;
  final String? email;
  final VoidCallback onRetry;
  final VoidCallback onSignOut;
  final Duration patience;

  const AccountPending({
    super.key,
    required this.loading,
    required this.onRetry,
    required this.onSignOut,
    this.error,
    this.email,
    this.patience = const Duration(seconds: 8),
  });

  @override
  State<AccountPending> createState() => _AccountPendingState();
}

class _AccountPendingState extends State<AccountPending> {
  Timer? _timer;
  bool _waitedEnough = false;

  @override
  void initState() {
    super.initState();
    _wait();
  }

  void _wait() {
    _timer?.cancel();
    _waitedEnough = false;
    _timer = Timer(widget.patience, () {
      if (mounted) setState(() => _waitedEnough = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final error = widget.error;
    if (error == null && !_waitedEnough) {
      return const Center(child: CircularProgressIndicator());
    }

    final message = error != null
        ? 'تعذّر تحميل بيانات الحساب.\n$error'
        : widget.loading
            ? 'الاتصال بالإنترنت بطيء أو منقطع، ولم تصل بيانات الحساب بعد.'
            : 'هذا الحساب غير مربوط بالمحل.\n'
                'إن كان حساب عامل: من حساب المدير افتح «العمال» ثم أضف '
                'العامل بنفس البريد وكلمة السر.';

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 48, color: Colors.grey),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            if (widget.email != null) ...[
              const SizedBox(height: 8),
              Text(widget.email!,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(fontSize: 12, color: Colors.grey)),
            ],
            const SizedBox(height: 16),
            ElevatedButton.icon(
              icon: const Icon(Icons.refresh),
              label: const Text('إعادة المحاولة'),
              onPressed: () {
                setState(_wait);
                widget.onRetry();
              },
            ),
            TextButton.icon(
              icon: const Icon(Icons.logout, color: Colors.red),
              label: const Text('تسجيل الخروج',
                  style: TextStyle(color: Colors.red)),
              onPressed: widget.onSignOut,
            ),
          ],
        ),
      ),
    );
  }
}
