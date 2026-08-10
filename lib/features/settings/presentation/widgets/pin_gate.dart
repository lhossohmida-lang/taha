import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/settings_repository.dart';

/// يغلّف الأقسام المحمية: لا يعرض المحتوى إلا بعد إدخال الرقم السرّي.
///
/// الفتح يدوم لحين إغلاق التطبيق — لا نطلب الرقم في كل تنقّل.
class PinGate extends ConsumerWidget {
  final Widget child;
  final String sectionName;

  const PinGate({super.key, required this.child, required this.sectionName});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(storeSettingsProvider);
    final unlocked = ref.watch(sectionUnlockedProvider(sectionName));

    // ريثما تُقرأ الإعدادات لا نكشف المحتوى.
    if (settingsAsync.isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final settings = settingsAsync.value ?? const StoreSettings();
    if (!settings.isLocked || unlocked) return child;

    return _PinPrompt(sectionName: sectionName, expectedHash: settings.pinHash);
  }
}

class _PinPrompt extends ConsumerStatefulWidget {
  final String sectionName;
  final String expectedHash;

  const _PinPrompt({required this.sectionName, required this.expectedHash});

  @override
  ConsumerState<_PinPrompt> createState() => _PinPromptState();
}

class _PinPromptState extends ConsumerState<_PinPrompt> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  String? _error;
  int _attempts = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit() {
    final entered = _controller.text.trim();
    if (entered.isEmpty) return;

    if (hashPin(entered) == widget.expectedHash) {
      ref.read(unlockedSectionsProvider.notifier).unlock(widget.sectionName);
    } else {
      setState(() {
        _attempts++;
        _error = 'الرقم غير صحيح';
        _controller.clear();
      });
      _focus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.sectionName),
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: const Color(0xFFA2829F).withOpacity(0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.lock_outline, size: 34, color: Color(0xFFA2829F)),
                ),
                const SizedBox(height: 18),
                Text(
                  'قسم «${widget.sectionName}» محمي',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 6),
                const Text(
                  'أدخل الرقم السرّي للمتابعة',
                  style: TextStyle(color: Colors.grey, fontSize: 13),
                ),
                const SizedBox(height: 22),
                TextField(
                  controller: _controller,
                  focusNode: _focus,
                  obscureText: true,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 22, letterSpacing: 8, color: Color(0xFF4A3546)),
                  decoration: InputDecoration(
                    hintText: '••••',
                    hintStyle: const TextStyle(letterSpacing: 8, color: Colors.grey),
                    errorText: _error,
                    border: const OutlineInputBorder(),
                    filled: true,
                    fillColor: Colors.white,
                  ),
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  onSubmitted: (_) => _submit(),
                ),
                if (_attempts >= 3) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'نسيت الرقم؟ يمكن لصاحب المحل إلغاؤه من الإعدادات على جهاز مفتوح.',
                    style: TextStyle(fontSize: 11, color: Colors.orange),
                    textAlign: TextAlign.center,
                  ),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: _submit,
                    child: const Text('فتح', style: TextStyle(fontSize: 16)),
                  ),
                ),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go('/sales');
                    }
                  },
                  child: const Text('رجوع إلى نقطة البيع'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
