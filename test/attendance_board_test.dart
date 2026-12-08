import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/auth/domain/models/user_model.dart';
import 'package:taha_boutique/features/employees/data/attendance_repository.dart';
import 'package:taha_boutique/features/employees/data/employee_repository.dart';
import 'package:taha_boutique/features/employees/domain/attendance.dart';
import 'package:taha_boutique/features/employees/presentation/widgets/attendance_board.dart';
import 'package:taha_boutique/features/settings/data/settings_repository.dart';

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
        workHoursProvider.overrideWithValue(const WorkHours()),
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
  testWidgets('بساعات الدوام: 5 ساعات = نصف يوم، والخروج المنسي يُسجَّل',
      (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final now = DateTime.now();
    final prev = DateTime(now.year, now.month - 1, 1);
    DateTime at(int day, int h) => DateTime(prev.year, prev.month, day, h);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        workHoursProvider
            .overrideWithValue(const WorkHours(fullDay: 8, halfDay: 4)),
        employeesListProvider.overrideWith((ref) => Stream.value([
              UserModel(
                uid: 'e1',
                email: '',
                name: 'دليلة',
                role: 'employee',
                createdAt: prev,
                salary: 1000,
                salaryType: 'daily',
                badgeCode: '99000001',
                badgeSince: prev,
              ),
            ])),
        attendanceMonthProvider.overrideWith((ref, month) => Stream.value([
              AttendanceDay('e1', dayKey(prev), [
                AttendanceSession(at(1, 8), at(1, 13)),
              ]),
              AttendanceDay('e1', dayKey(at(2, 0)), [
                AttendanceSession(at(2, 9)),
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
    expect(find.textContaining('اليوم الكامل 8 ساعات'), findsOneWidget);
    await tester.tap(find.byTooltip('الشهر السابق'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('دليلة'));
    await tester.pumpAndSettle();

    expect(find.text('500 DA'), findsOneWidget);
    expect(find.text('ساعات'), findsOneWidget);
    expect(find.text('5:00'), findsWidgets);

    await tester.ensureVisible(find.text('1').first);
    await tester.tap(find.text('1').first);
    await tester.pumpAndSettle();
    expect(find.text('مدّة العمل: 5:00'), findsOneWidget);
    expect(find.text('يُحسب نصف يوم'), findsOneWidget);
    await tester.tap(find.text('إغلاق'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('2').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('لم يُسجَّل خروجه'), findsOneWidget);
    expect(find.text('تسجيل الخروج'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
