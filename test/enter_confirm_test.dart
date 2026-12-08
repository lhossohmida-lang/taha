import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/shared/services/enter_confirm.dart';

void main() {
  late EnterConfirmListener listener;
  setUp(() => listener = EnterConfirmListener()..attach());
  tearDown(() => listener.detach());

  final log = <String>[];

  /// يفتح نافذة فيها [content] وأزرار [actions].
  Future<void> open(
    WidgetTester tester, {
    Widget? content,
    required List<Widget> Function(BuildContext) actions,
  }) async {
    log.clear();
    await tester.pumpWidget(MaterialApp(
      key: UniqueKey(), // نافذة سابقة لا تبقى مفتوحة فوق الجديدة.
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (ctx) =>
                  AlertDialog(content: content, actions: actions(ctx)),
            ),
            child: const Text('افتح'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();
  }

  Future<void> enter(WidgetTester tester) async {
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
  }

  List<Widget> cancelAndSave(BuildContext ctx, {bool enabled = true}) => [
        TextButton(
            onPressed: () => log.add('cancel'), child: const Text('إلغاء')),
        ElevatedButton(
            onPressed: enabled ? () => log.add('save') : null,
            child: const Text('حفظ')),
      ];

  testWidgets('يضغط زر التأكيد', (tester) async {
    await open(tester, actions: cancelAndSave);
    await enter(tester);
    expect(log, ['save']);
  });

  testWidgets('زرّان نصّيان: الأخير هو التأكيد', (tester) async {
    await open(tester,
        actions: (ctx) => [
              TextButton(
                  onPressed: () => log.add('cancel'),
                  child: const Text('إلغاء')),
              TextButton(
                  onPressed: () => log.add('delete'),
                  child: const Text('حذف')),
            ]);
    await enter(tester);
    expect(log, ['delete']);
  });

  testWidgets('زر معطّل: لا يُضغط «إلغاء» بدله', (tester) async {
    await open(tester,
        actions: (ctx) => cancelAndSave(ctx, enabled: false));
    await enter(tester);
    expect(log, isEmpty);
  });

  testWidgets('زر في محتوى النافذة لا يسبق أزرارها', (tester) async {
    await open(
      tester,
      content: ElevatedButton(
          onPressed: () => log.add('content'), child: const Text('داخل')),
      actions: cancelAndSave,
    );
    await enter(tester);
    expect(log, ['save']);
  });

  testWidgets('حقل بلا onSubmitted يؤكّد، ومسح الباركود لا يؤكّد',
      (tester) async {
    await open(tester,
        content: const TextField(autofocus: true), actions: cancelAndSave);

    for (final digit in ['6', '1', '3', '0', '9']) {
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1, character: digit);
    }
    await enter(tester);
    expect(log, isEmpty);

    await enter(tester);
    expect(log, ['save']);
  });

  testWidgets('حقل له فعله أو متعدّد الأسطر يبقى له', (tester) async {
    await open(tester,
        content: TextField(autofocus: true, onSubmitted: (_) {}),
        actions: cancelAndSave);
    await enter(tester);
    expect(log, isEmpty);

    await open(tester,
        content: const TextField(autofocus: true, maxLines: 3),
        actions: cancelAndSave);
    await enter(tester);
    expect(log, isEmpty);
  });

  testWidgets('زر مركَّز بـ Tab يُضغط هو', (tester) async {
    await open(tester,
        actions: (ctx) => [
              TextButton(
                  autofocus: true,
                  onPressed: () => log.add('cancel'),
                  child: const Text('إلغاء')),
              ElevatedButton(
                  onPressed: () => log.add('save'), child: const Text('حفظ')),
            ]);
    await enter(tester);
    expect(log, ['cancel']);
  });

  testWidgets('بطاقة سفلية: الزر الممتلئ', (tester) async {
    log.clear();
    await tester.pumpWidget(MaterialApp(
      key: UniqueKey(), // نافذة سابقة لا تبقى مفتوحة فوق الجديدة.
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              builder: (_) => ElevatedButton(
                  onPressed: () => log.add('pay'), child: const Text('دفعة')),
            ),
            child: const Text('افتح'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();
    await enter(tester);
    expect(log, ['pay']);
  });

  testWidgets('الشاشة العادية لا تُمسّ، إلّا إن طلبت', (tester) async {
    log.clear();
    Widget page(bool wrapped) {
      final body = Column(children: [
        const TextField(autofocus: true),
        ElevatedButton(
            onPressed: () => log.add('page'), child: const Text('حفظ')),
      ]);
      return MaterialApp(
        key: ValueKey(wrapped),
        home: Scaffold(body: wrapped ? EnterConfirms(child: body) : body),
      );
    }

    await tester.pumpWidget(page(false));
    await tester.pumpAndSettle();
    await enter(tester);
    expect(log, isEmpty);

    await tester.pumpWidget(page(true));
    await tester.pumpAndSettle();
    await enter(tester);
    expect(log, ['page']);
  });
}
