import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/employees/domain/attendance.dart';
import 'package:taha_boutique/shared/services/badge_scan.dart';

AttendanceDay _day(List<AttendanceSession> s) =>
    AttendanceDay('e', '2026-12-07', s);

DateTime _at(int h, [int m = 0]) => DateTime(2026, 12, 7, h, m);

void main() {
  test('أول تمريرة دخول، والثانية خروج', () {
    expect(applyScan(null, _at(8)).kind, ScanKind.checkIn);
    final out = applyScan(_day([AttendanceSession(_at(8))]), _at(12));
    expect(out.kind, ScanKind.checkOut);
    expect(out.session.checkIn, _at(8));
    expect(out.session.checkOut, _at(12));
  });

  test('بعد الخروج تمريرة جديدة دخول مسائي', () {
    final day = _day([AttendanceSession(_at(8), _at(12))]);
    expect(applyScan(day, _at(14)).kind, ScanKind.checkIn);
  });

  test('تمريرتان متتاليتان تُحسبان واحدة', () {
    final day = _day([AttendanceSession(_at(8))]);
    expect(applyScan(day, _at(8).add(const Duration(seconds: 5))).kind,
        ScanKind.duplicate);
  });

  test('نصفا اليوم', () {
    expect(_day([AttendanceSession(_at(8), _at(12))]).evening, isFalse);
    expect(_day([AttendanceSession(_at(8), _at(13, 10))]).evening, isFalse);
    final full = _day([AttendanceSession(_at(8), _at(19))]);
    expect(full.morning && full.evening, isTrue);
    final pm = _day([AttendanceSession(_at(14))]);
    expect(pm.morning, isFalse);
    expect(pm.evening, isTrue);
  });

  test('الغياب: لا قبل البطاقة ولا خارج البرنامج ولا اليوم', () {
    HalfState state(DateTime date, {List<String> shifts = const []}) =>
        halfState(
          date: date,
          evening: false,
          day: null,
          shifts: shifts,
          now: _at(10),
          since: DateTime(2026, 12, 3),
        );
    expect(state(DateTime(2026, 12, 7)), HalfState.pending);
    expect(state(DateTime(2026, 12, 2)), HalfState.off);
    expect(state(DateTime(2026, 12, 5)), HalfState.absent);
    // 4 ديسمبر 2026 جمعة، وليست في برنامجه.
    expect(state(DateTime(2026, 12, 4), shifts: ['sat_am']), HalfState.off);
    expect(state(DateTime(2026, 12, 5), shifts: ['sat_am']), HalfState.absent);
  });

  test('قارئ سريع يُلتقط، والكتابة اليدوية لا', () {
    final scanner = ScanBuffer();
    var t = _at(9);
    for (final c in '99123456'.split('')) {
      t = t.add(const Duration(milliseconds: 20));
      scanner.add(c, t);
    }
    expect(scanner.take(t.add(const Duration(milliseconds: 20))), '99123456');

    final human = ScanBuffer();
    for (final c in '99123456'.split('')) {
      t = t.add(const Duration(milliseconds: 300));
      human.add(c, t);
    }
    expect(human.take(t.add(const Duration(milliseconds: 300))), isNull);
  });
}
