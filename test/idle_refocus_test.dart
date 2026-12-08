import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/shared/widgets/idle_refocus.dart';

void main() {
  late FocusNode search;
  late FocusNode other;
  setUp(() {
    search = FocusNode();
    other = FocusNode();
  });
  tearDown(() {
    search.dispose();
    other.dispose();
  });

  Future<void> pumpScreen(WidgetTester tester) => tester.pumpWidget(MaterialApp(
        home: IdleRefocus(
          focusNode: search,
          child: Builder(
            builder: (context) => Scaffold(
              drawer: const Drawer(child: Text('القائمة')),
              appBar: AppBar(),
              body: Column(children: [
                TextField(focusNode: search),
                TextField(focusNode: other),
                TextButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => const AlertDialog(content: Text('نافذة')),
                  ),
                  child: const Text('افتح'),
                ),
              ]),
            ),
          ),
        ),
      ));

  const second = Duration(milliseconds: 1100);

  testWidgets('يعود إلى خانة البحث بعد ثانية سكون لا قبلها', (tester) async {
    await pumpScreen(tester);
    await tester.pump(second);
    expect(search.hasPrimaryFocus, isTrue);

    search.unfocus();
    await tester.pump(const Duration(milliseconds: 500));
    expect(search.hasPrimaryFocus, isFalse);
    await tester.pump(second);
    expect(search.hasPrimaryFocus, isTrue);
  });

  testWidgets('لا يخطف المؤشر من خانة أخرى', (tester) async {
    await pumpScreen(tester);
    other.requestFocus();
    await tester.pump();
    await tester.pump(second);
    await tester.pump(second);
    expect(other.hasPrimaryFocus, isTrue);
  });

  testWidgets('ينتظر إغلاق النافذة ثم يعود', (tester) async {
    await pumpScreen(tester);
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();
    await tester.pump(second);
    await tester.pump(second);
    expect(search.hasPrimaryFocus, isFalse);

    await tester.tapAt(const Offset(5, 5)); // خارج النافذة
    await tester.pumpAndSettle();
    await tester.pump(second);
    expect(search.hasPrimaryFocus, isTrue);
  });

  testWidgets('لا يعود والقائمة الجانبية مفتوحة', (tester) async {
    await pumpScreen(tester);
    search.unfocus();
    tester.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
    await tester.pumpAndSettle();
    await tester.pump(second);
    await tester.pump(second);
    expect(search.hasPrimaryFocus, isFalse);

    tester.state<ScaffoldState>(find.byType(Scaffold)).closeDrawer();
    await tester.pumpAndSettle();
    await tester.pump(second);
    expect(search.hasPrimaryFocus, isTrue);
  });
}
