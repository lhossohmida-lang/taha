import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/auth/domain/models/user_model.dart';
import 'package:taha_boutique/features/employees/data/attendance_repository.dart';
import 'package:taha_boutique/features/employees/data/employee_repository.dart';
import 'package:taha_boutique/features/employees/domain/attendance.dart';
import 'package:taha_boutique/features/employees/presentation/widgets/attendance_board.dart';

void main() {
  testWidgets('تقويم الحضور يُرسم على عرض هاتف ويعرض الدخول والخروج',
      (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final now = DateTime.now();
    final first = DateTime(now.year, now.month, 1);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        employeesListProvider.overrideWith((ref) => Stream.value([
              UserModel(
                uid: 'e1',
                email: '',
                name: 'دليلة',
                role: 'employee',
                createdAt: first,
                salary: 1000,
                salaryType: 'daily',
                badgeCode: '99000001',
                badgeSince: first,
              ),
            ])),
        attendanceMonthProvider.overrideWith((ref, month) => Stream.value([
              AttendanceDay('e1', dayKey(first), [
                AttendanceSession(
                    DateTime(first.year, first.month, 1, 8),
                    DateTime(first.year, first.month, 1, 18)),
              ]),
            ])),
      ],
      child: const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: AttendanceBoard()),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('دليلة'));
    await tester.pumpAndSettle();

    // يوم كامل = يوم حضور واحد وأجره.
    expect(find.text('1000 DA'), findsOneWidget);

    await tester.ensureVisible(find.text('1').first);
    await tester.tap(find.text('1').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('دخول 08:00'), findsWidgets);
    expect(find.textContaining('خروج 18:00'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
