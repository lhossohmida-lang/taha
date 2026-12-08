import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../services/update_controller.dart';
import '../services/update_service.dart';

String _headline(UpdateController c) {
  final version = c.info!.version;
  return switch (c.phase) {
    UpdatePhase.downloading =>
      'ينزّل التحديث $version… ${(c.progress * 100).clamp(0, 100).toInt()}%',
    UpdatePhase.installing => 'يثبَّت التحديث $version…',
    UpdatePhase.failed => 'تعذّر تحديث $version',
    _ => 'تحديث جديد $version جاهز',
  };
}

/// أزرار الحالة الحالية، مشتركة بين شاشة القفل والشريط.
List<Widget> _actions(UpdateController c) {
  final info = c.info!;
  return [
    if (c.phase == UpdatePhase.ready)
      FilledButton.icon(
        icon: Icon(c.isWindows ? Icons.system_update_alt : Icons.download),
        label: Text(c.isWindows ? 'تثبيت الآن' : 'تحميل التحديث'),
        onPressed: c.install,
      ),
    if (c.phase == UpdatePhase.failed) ...[
      FilledButton.icon(
        icon: const Icon(Icons.refresh),
        label: const Text('إعادة المحاولة'),
        onPressed: () => c.check(manual: true),
      ),
      TextButton(
        onPressed: () => UpdateService.openInBrowser(info),
        child: const Text('التحميل من المتصفّح'),
      ),
    ],
    if (c.phase != UpdatePhase.installing)
      TextButton(onPressed: c.dismiss, child: const Text('لاحقاً')),
  ];
}

/// بطاقة شاشة القفل: أول ما يُفتح التطبيق، قبل أي بيع.
///
/// على ويندوز يُثبَّت التحديث وحده إن اكتمل تنزيله والقفل ما زال ظاهراً.
class UpdateCard extends StatelessWidget {
  const UpdateCard({super.key, this.controller});

  final UpdateController? controller;

  @override
  Widget build(BuildContext context) {
    final c = controller ?? updateController;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        if (!c.visible) return const SizedBox.shrink();
        return Card(
          margin: const EdgeInsets.only(top: 16),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Text(_headline(c),
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                if (c.phase == UpdatePhase.downloading) ...[
                  LinearProgressIndicator(value: c.progress),
                  const SizedBox(height: 6),
                  const Text('سيُثبَّت ويُعاد فتح التطبيق وحده',
                      style: TextStyle(fontSize: 12, color: Colors.grey)),
                ],
                if (c.phase == UpdatePhase.failed)
                  Text('${c.error}',
                      style: const TextStyle(color: Colors.red, fontSize: 12)),
                const SizedBox(height: 4),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  children: _actions(c),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// شريط أعلى كل شاشة بعد فتح التطبيق. يوضع في `MaterialApp.builder`.
class UpdateFrame extends StatelessWidget {
  const UpdateFrame({super.key, required this.child, this.controller});

  final Widget child;
  final UpdateController? controller;

  @override
  Widget build(BuildContext context) {
    final c = controller ?? updateController;
    return ListenableBuilder(
      listenable: c,
      child: child,
      builder: (context, screen) {
        // بنية ثابتة (ظهر الشريط أو لم يظهر) حتى لا تُفقد حالة الشاشة تحته.
        return Column(
          children: [
            if (c.visible) _bar(context, c) else const SizedBox.shrink(),
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeTop: c.visible,
                child: screen!,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _bar(BuildContext context, UpdateController c) {
    return Material(
      color: const Color(0xFFFFF4D6),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 4,
              children: [
                Text(
                  c.phase == UpdatePhase.ready && c.isWindows
                      ? '${_headline(c)} — التثبيت يغلق التطبيق ويعيد فتحه، أكمل البيعة أولاً'
                      : _headline(c),
                  style: const TextStyle(
                      color: Color(0xFF4A3546), fontWeight: FontWeight.bold),
                ),
                Wrap(spacing: 8, children: _actions(c)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// في الإعدادات: رقم الإصدار وفحص يدوي يُظهر سبب الفشل إن وُجد.
class UpdateTile extends StatelessWidget {
  const UpdateTile({super.key, this.controller});

  final UpdateController? controller;

  @override
  Widget build(BuildContext context) {
    final c = controller ?? updateController;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final status = switch (c.phase) {
          UpdatePhase.idle => 'اضغط للتحقق من وجود تحديث',
          UpdatePhase.checking => 'جارٍ التحقق…',
          UpdatePhase.upToDate => 'أنت على آخر إصدار',
          UpdatePhase.failed => '${c.error}',
          _ => _headline(c),
        };
        return Card(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ListTile(
                  leading: const Icon(Icons.system_update_alt),
                  title: const Text('الإصدار ${AppConstants.appVersion}'),
                  subtitle: Text(status),
                  trailing: OutlinedButton(
                    onPressed: c.phase == UpdatePhase.checking ||
                            c.phase == UpdatePhase.downloading
                        ? null
                        : () => c.check(manual: true),
                    child: const Text('تحقّق الآن'),
                  ),
                ),
                if (c.info != null && c.phase == UpdatePhase.ready)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: FilledButton(
                      onPressed: c.install,
                      child: Text(
                          c.isWindows ? 'تثبيت الآن' : 'تحميل التحديث'),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
