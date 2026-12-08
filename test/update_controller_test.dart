import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taha_boutique/shared/services/update_controller.dart';
import 'package:taha_boutique/shared/services/update_service.dart';
import 'package:taha_boutique/shared/widgets/update_card.dart';

const _info =
    UpdateInfo(version: '9.0.0', url: 'u', sha256Hex: 'x', size: 10);

class _Fake {
  int installs = 0;
  int downloads = 0;
  bool offline = false;
  bool locked = true;
  Completer<File>? slow;

  UpdateController controller({bool windows = true}) => UpdateController(
        windows: windows,
        fetch: () async {
          if (offline) throw const SocketException('offline');
          return _info;
        },
        download: (info, onProgress) {
          downloads++;
          onProgress(0.5);
          return slow?.future ?? Future.value(File('setup.exe'));
        },
        install: (info, file) async => installs++,
      )..isLocked = () => locked;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('القفل ظاهر: يثبَّت وحده، ومرّة واحدة لكل إصدار', () async {
    final fake = _Fake();
    await fake.controller().check();
    expect(fake.installs, 1);

    // التثبيت لم ينجح (نفس الإصدار) ثم فُتح التطبيق من جديد.
    final again = fake.controller();
    await again.check();
    expect(fake.installs, 1);
    expect(again.visible, isTrue);
    expect(again.phase, UpdatePhase.ready);
  });

  test('فُتح القفل أثناء التنزيل: لا يُغلق، ويبقى ظاهراً', () async {
    final fake = _Fake()..slow = Completer<File>();
    final c = fake.controller();
    final running = c.check();
    await Future<void>.delayed(Duration.zero);
    expect(c.phase, UpdatePhase.downloading);

    fake.locked = false;
    fake.slow!.complete(File('setup.exe'));
    await running;
    expect(fake.installs, 0);
    expect(c.visible, isTrue);
    await c.install();
    expect(fake.installs, 1);
  });

  test('بلا شبكة: لا شريط، والسبب محفوظ للفحص اليدوي', () async {
    final fake = _Fake()..offline = true;
    final c = fake.controller();
    await c.check();
    expect(c.visible, isFalse);
    expect(c.phase, UpdatePhase.failed);
    expect(c.error, contains('offline'));
  });

  test('تحديث جاهز لا يضيع إن انقطعت الشبكة لاحقاً', () async {
    final fake = _Fake()..locked = false;
    final c = fake.controller();
    await c.check();
    fake.offline = true;
    await c.check();
    expect(c.phase, UpdatePhase.ready);
    expect(fake.downloads, 1);
  });

  testWidgets('الشريط يظهر فوق الشاشة وزرّه يثبّت', (tester) async {
    final fake = _Fake()..locked = false;
    final c = fake.controller();
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: UpdateFrame(controller: c, child: child!),
      ),
      home: const Scaffold(body: TextField()),
    ));
    await tester.enterText(find.byType(TextField), 'بيعة جارية');
    expect(find.text('تثبيت الآن'), findsNothing);

    await c.check();
    await tester.pump();
    expect(find.textContaining('تحديث جديد 9.0.0'), findsOneWidget);
    // ظهور الشريط لا يمسح ما في الشاشة.
    expect(find.text('بيعة جارية'), findsOneWidget);

    await tester.tap(find.text('تثبيت الآن'));
    await tester.pump();
    expect(fake.installs, 1);

    await tester.tap(find.text('لاحقاً'));
    await tester.pump();
    expect(find.text('تثبيت الآن'), findsNothing);
  });
}
