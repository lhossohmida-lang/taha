import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/employees/domain/attendance.dart';
import 'package:taha_boutique/features/settings/data/settings_repository.dart';
import 'package:taha_boutique/features/settings/presentation/screens/settings_screen.dart';

Future<void> _pump(WidgetTester tester, WorkHours hours) async {
  tester.view.physicalSize = const Size(360, 700);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [workHoursProvider.overrideWithValue(hours)],
    child: const MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: SingleChildScrollView(child: WorkHoursSection())),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('قسم دوام العمال يُرسم على الهاتف ويعرض القيم', (tester) async {
    await _pump(tester, const WorkHours(fullDay: 8, halfDay: 4.5));
    expect(find.text('دوام العمال'), findsOneWidget);
    expect(find.widgetWithText(TextField, '8'), findsOneWidget);
    expect(find.widgetWithText(TextField, '4.5'), findsOneWidget);
    expect(find.textContaining('نصف اليوم غير مفعّل'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ينبّه حين يكون نصف اليوم غير صالح', (tester) async {
    await _pump(tester, const WorkHours(fullDay: 6, halfDay: 6));
    expect(find.textContaining('نصف اليوم غير مفعّل'), findsOneWidget);
  });
}
