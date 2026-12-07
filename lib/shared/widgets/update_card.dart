import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/update_service.dart';

/// تظهر في شاشة القفل: أول ما يُفتح التطبيق، قبل أي بيع.
///
/// على ويندوز ينزّل التحديث ويثبّته وحده. فتح التطبيق أثناء التنزيل يؤجّل
/// التثبيت إلى التشغيل القادم، فلا يُغلق التطبيق وسط بيعة.
class UpdateCard extends StatefulWidget {
  const UpdateCard({super.key});

  @override
  State<UpdateCard> createState() => _UpdateCardState();
}

class _UpdateCardState extends State<UpdateCard> {
  UpdateInfo? _info;
  double _progress = 0;
  String? _error;
  bool _skipped = false;

  @override
  void initState() {
    super.initState();
    if (!kDebugMode) _run();
  }

  Future<void> _run() async {
    final info = await UpdateService.check();
    if (info == null || !mounted) return;
    setState(() => _info = info);
    if (!Platform.isWindows) return;
    try {
      final file = await UpdateService.download(info, (p) {
        if (mounted) setState(() => _progress = p);
      });
      if (!mounted || _skipped) return;
      await UpdateService.installWindows(file);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    if (info == null || _skipped) return const SizedBox.shrink();

    return Card(
      margin: const EdgeInsets.only(top: 16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Text('تحديث جديد ${info.version}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            if (_error != null)
              Text('تعذّر التحديث: $_error',
                  style: const TextStyle(color: Colors.red, fontSize: 12))
            else if (Platform.isWindows) ...[
              LinearProgressIndicator(value: _progress),
              const SizedBox(height: 6),
              const Text('سيُثبَّت ويُعاد فتح التطبيق وحده',
                  style: TextStyle(fontSize: 12, color: Colors.grey)),
            ] else
              ElevatedButton.icon(
                icon: const Icon(Icons.download),
                label: const Text('تحميل التحديث'),
                onPressed: () => UpdateService.openApk(info),
              ),
            TextButton(
              onPressed: () => setState(() => _skipped = true),
              child: const Text('تخطّي هذه المرّة'),
            ),
          ],
        ),
      ),
    );
  }
}
