import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/employees/domain/attendance.dart';
import 'package:taha_boutique/features/settings/data/settings_repository.dart';

DateTime _at(int day, int h, [int m = 0]) => DateTime(2026, 12, day, h, m);

AttendanceDay _day(List<AttendanceSession> s) =>
    AttendanceDay('e', '2026-12-07', s);

void main() {
  const rule = WorkHours(fullDay: 8, halfDay: 4);

  test('ساعات اليوم: يوم كامل، نصف يوم، لا شيء', () {
    expect(rule.credit(const Duration(hours: 8)), 1);
    expect(rule.credit(const Duration(hours: 9, minutes: 30)), 1);
    expect(rule.credit(const Duration(hours: 7, minutes: 59)), 0.5);
    expect(rule.credit(const Duration(hours: 4)), 0.5);
    expect(rule.credit(const Duration(hours: 3, minutes: 59)), 0);
    // نصف يوم غير صالح (0 أو ≥ اليوم الكامل) ⇒ لا نصف أيام.
    expect(const WorkHours(fullDay: 8).credit(const Duration(hours: 5)), 0);
    expect(const WorkHours(fullDay: 6, halfDay: 6)
        .credit(const Duration(hours: 5)), 0);
    expect(const WorkHours().enabled, isFalse);
  });

  test('المدّة: مجموع الحصص، والمفتوحة اليوم حتى الآن، والمنسيّة لا تُحسب', () {
    final split = _day([
      AttendanceSession(_at(7, 8), _at(7, 12)),
      AttendanceSession(_at(7, 14), _at(7, 17, 30)),
    ]);
    expect(workedTime(split, _at(8, 9)), const Duration(hours: 7, minutes: 30));

    final open = _day([AttendanceSession(_at(7, 9))]);
    expect(workedTime(open, _at(7, 11, 15)),
        const Duration(hours: 2, minutes: 15));
    // نسي الخروج في يوم مضى: صفر حتى يُسجَّل خروجه.
    expect(workedTime(open, _at(8, 10)), Duration.zero);
    expect(workedTime(null, _at(8, 10)), Duration.zero);
  });

  test('نصف اليوم يُلوَّن في الفترة التي عمل فيها أكثر', () {
    final now = _at(9, 10);
    final morning = _day([AttendanceSession(_at(7, 8), _at(7, 13))]);
    expect(presence(morning, rule, now), (morning: true, evening: false));

    final evening = _day([AttendanceSession(_at(7, 12), _at(7, 18))]);
    expect(presence(evening, rule, now), (morning: false, evening: true));

    final full = _day([AttendanceSession(_at(7, 8), _at(7, 16))]);
    expect(presence(full, rule, now), (morning: true, evening: true));

    final short = _day([AttendanceSession(_at(7, 8), _at(7, 10))]);
    expect(presence(short, rule, now), (morning: false, evening: false));
    // بلا قاعدة: الطريقة القديمة (حضر صباحاً).
    expect(presence(short, const WorkHours(), now),
        (morning: true, evening: false));
  });

  test('حالة النصف تتبع القاعدة: حضور قصير = غياب', () {
    HalfState state(AttendanceDay day, WorkHours hours) => halfState(
          date: DateTime(2026, 12, 7),
          evening: false,
          day: day,
          shifts: const [],
          now: _at(9, 10),
          since: DateTime(2026, 12, 1),
          hours: hours,
        );
    final short = _day([AttendanceSession(_at(7, 8), _at(7, 10))]);
    expect(state(short, const WorkHours()), HalfState.present);
    expect(state(short, rule), HalfState.absent);
  });

  test('الإعدادات تقرأ الساعات وتتحمّل القيم القديمة والخاطئة', () {
    expect(StoreSettings.fromMap(const {}).workHours.enabled, isFalse);
    final s = StoreSettings.fromMap(const {'fullDayHours': 8, 'halfDayHours': 4.5});
    expect(s.workHours.fullDay, 8);
    expect(s.workHours.halfDay, 4.5);
    expect(StoreSettings.fromMap(const {'fullDayHours': 'x'}).fullDayHours, 0);
    expect(StoreSettings.fromMap(const {'fullDayHours': 99}).fullDayHours, 24);
    expect(StoreSettings.fromMap(const {'fullDayHours': -3}).fullDayHours, 0);
  });
}
