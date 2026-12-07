import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/auth/domain/models/user_model.dart';
import 'package:taha_boutique/shared/services/badge_scan.dart';

/// Enter الذي ليس لبطاقة يجب أن يبقى يعمل كما كان.
void main() {
  testWidgets('Enter العادي يمرّ إلى الشاشة', (tester) async {
    var enters = 0;
    final listener = BadgeScanListener(
      employees: () => <UserModel>[],
      storeId: () => 'store',
    )..attach();
    addTearDown(listener.detach);

    await tester.pumpWidget(MaterialApp(
      home: Focus(
        autofocus: true,
        onKeyEvent: (_, e) {
          if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.enter) {
            enters++;
          }
          return KeyEventResult.ignored;
        },
        child: const SizedBox(),
      ),
    ));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.digit9);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);

    expect(enters, 1);
  });

  testWidgets('البطاقة تُسجَّل ولا يصل Enter إلى البيع ولا يبقى الرقم',
      (tester) async {
    final scanned = <String>[];
    var enters = 0;
    var changed = '';
    final controller = TextEditingController();
    final listener = BadgeScanListener(
      employees: () => [
        UserModel(
          uid: 'e1',
          email: '',
          name: 'ريان',
          role: 'employee',
          createdAt: DateTime(2026),
          badgeCode: '99123456',
        ),
      ],
      storeId: () => 'store',
      onBadge: (_, e) async => scanned.add(e.name),
    )..attach();
    addTearDown(listener.detach);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Focus(
          canRequestFocus: false,
          onKeyEvent: (_, e) {
            if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.enter) {
              enters++;
            }
            return KeyEventResult.ignored;
          },
          child: TextField(
            controller: controller,
            autofocus: true,
            onChanged: (v) => changed = v,
          ),
        ),
      ),
    ));
    await tester.pump();

    const code = '99123456';
    // ما كتبه القارئ في الحقل المركَّز.
    await tester.enterText(find.byType(TextField), 'ab$code');
    for (final c in code.split('')) {
      final key = LogicalKeyboardKey(c.codeUnitAt(0));
      await tester.sendKeyDownEvent(key, character: c);
      await tester.sendKeyUpEvent(key);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();

    expect(scanned, ['ريان']);
    expect(enters, 0);
    expect(controller.text, 'ab');
    expect(changed, 'ab');
  });
}
