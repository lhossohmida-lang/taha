import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/shared/services/scan_digits.dart';

const _row = {
  '1': PhysicalKeyboardKey.digit1,
  '2': PhysicalKeyboardKey.digit2,
  '3': PhysicalKeyboardKey.digit3,
  '4': PhysicalKeyboardKey.digit4,
  '5': PhysicalKeyboardKey.digit5,
  '6': PhysicalKeyboardKey.digit6,
  '7': PhysicalKeyboardKey.digit7,
  '8': PhysicalKeyboardKey.digit8,
  '9': PhysicalKeyboardKey.digit9,
  '0': PhysicalKeyboardKey.digit0,
};

const french = {
  '1': '&', '2': 'é', '3': '"', '4': "'", '5': '(',
  '6': '-', '7': 'è', '8': '_', '9': 'ç', '0': 'à',
};
const shifted = {
  '1': '!', '2': '@', '3': '#', '4': r'$', '5': '%',
  '6': '^', '7': '&', '8': '*', '9': '(', '0': ')',
};

void main() {
  late TextEditingController c;
  late List<String> submitted;

  Future<void> open(WidgetTester tester, {String text = ''}) async {
    c = TextEditingController(text: text);
    submitted = [];
    final listener = ScanDigitsListener()..attach();
    addTearDown(listener.detach);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TextField(
            controller: c, autofocus: true, onSubmitted: submitted.add),
      ),
    ));
    await tester.pump();
  }

  /// كما يفعل ويندوز: حدث المفتاح أولاً، ثم يصل الحرف إلى الخانة.
  Future<void> scan(WidgetTester tester, String code, Map<String, String> map,
      {Duration wait = Duration.zero}) async {
    for (final d in code.split('')) {
      final ch = map[d]!;
      await tester.sendKeyDownEvent(LogicalKeyboardKey(d.codeUnitAt(0)),
          character: ch, physicalKey: _row[d]);
      tester.testTextInput.enterText(c.text + ch);
      await tester.sendKeyUpEvent(LogicalKeyboardKey(d.codeUnitAt(0)),
          physicalKey: _row[d]);
      if (wait > Duration.zero) {
        await tester.runAsync(() => Future<void>.delayed(wait));
      }
    }
  }

  for (final (name, map) in [('فرنسية', french), ('Shift', shifted)]) {
    testWidgets('لوحة $name: الخانة تأخذ الأرقام عند Enter', (tester) async {
      await open(tester);
      await scan(tester, '61301234', map);
      expect(c.text, isNot('61301234'));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(c.text, '61301234');
    });
  }

  testWidgets('قارئ بلا Enter، والنص السابق يبقى', (tester) async {
    await open(tester, text: 'عباية ');
    c.selection = TextSelection.collapsed(offset: c.text.length);
    await scan(tester, '1234567890', shifted);
    await tester.pump(const Duration(milliseconds: 200));
    expect(c.text, 'عباية 1234567890');
  });

  testWidgets('الكتابة اليدوية البطيئة لا تُمسّ', (tester) async {
    await open(tester);
    await scan(tester, '1234', shifted,
        wait: const Duration(milliseconds: 140));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(c.text, r'!@#$');
  });
}
