/// منطق الحضور — دوال صافية بلا قاعدة بيانات.
library;

/// الساعة التي يبدأ عندها «المساء».
const int kEveningStartHour = 13;

String dayKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String monthKey(DateTime d) => dayKey(d).substring(0, 7);

const _weekdays = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];

class AttendanceSession {
  final DateTime checkIn;
  final DateTime? checkOut;

  const AttendanceSession(this.checkIn, [this.checkOut]);

  /// مفتاح الحصّة في قاعدة البيانات.
  String get key => '${checkIn.millisecondsSinceEpoch}';

  /// حصّة صباحية: دخل قبل الواحدة.
  bool get coversMorning => checkIn.hour < kEveningStartHour;

  /// مسائية: دخل بعد الواحدة، أو بقي ساعة على الأقل بعدها.
  bool get coversEvening {
    if (checkIn.hour >= kEveningStartHour) return true;
    final out = checkOut;
    if (out == null) return false;
    final start = DateTime(
        checkIn.year, checkIn.month, checkIn.day, kEveningStartHour);
    return out.difference(start).inMinutes >= 60;
  }
}

class AttendanceDay {
  final String employeeId;
  final String date;
  final List<AttendanceSession> sessions;

  const AttendanceDay(this.employeeId, this.date, this.sessions);

  bool get morning => sessions.any((s) => s.coversMorning);
  bool get evening => sessions.any((s) => s.coversEvening);

  /// الحصّة المفتوحة (دخل ولم يخرج).
  AttendanceSession? get open {
    for (final s in sessions.reversed) {
      if (s.checkOut == null) return s;
    }
    return null;
  }

  factory AttendanceDay.fromMap(Map<String, dynamic> map) {
    final sessions = <AttendanceSession>[];
    final raw = map['sessions'];
    if (raw is Map) {
      for (final value in raw.values) {
        if (value is! Map) continue;
        final checkIn = DateTime.tryParse('${value['in']}');
        if (checkIn == null) continue;
        sessions.add(AttendanceSession(
            checkIn, DateTime.tryParse('${value['out']}')));
      }
    }
    sessions.sort((a, b) => a.checkIn.compareTo(b.checkIn));
    return AttendanceDay(
        '${map['employeeId']}', '${map['date']}', sessions);
  }
}

enum ScanKind { checkIn, checkOut, duplicate }

class ScanOutcome {
  final ScanKind kind;
  final AttendanceSession session;

  const ScanOutcome(this.kind, this.session);
}

/// ماذا يعني تمرير البطاقة الآن؟
///
/// حصّة مفتوحة ⇒ خروج، وإلا ⇒ دخول. وتمريرتان خلال دقيقة تُحسبان واحدة.
ScanOutcome applyScan(AttendanceDay? day, DateTime now) {
  for (final s in day?.sessions ?? const <AttendanceSession>[]) {
    final last = s.checkOut ?? s.checkIn;
    if (now.difference(last).inSeconds.abs() < 60) {
      return ScanOutcome(ScanKind.duplicate, s);
    }
  }
  final open = day?.open;
  if (open != null) {
    return ScanOutcome(
        ScanKind.checkOut, AttendanceSession(open.checkIn, now));
  }
  return ScanOutcome(ScanKind.checkIn, AttendanceSession(now));
}

enum HalfState { present, absent, off, pending }

/// حالة نصف يوم في التقويم.
///
/// الغياب لا يُحسب قبل [since] (تاريخ إصدار البطاقة)، ولا في فترة خارج
/// برنامج العامل، ولا في اليوم الجاري لأنه لم ينتهِ.
HalfState halfState({
  required DateTime date,
  required bool evening,
  required AttendanceDay? day,
  required List<String> shifts,
  required DateTime now,
  required DateTime? since,
}) {
  final present = evening ? day?.evening : day?.morning;
  if (present == true) return HalfState.present;

  final today = DateTime(now.year, now.month, now.day);
  if (!date.isBefore(today)) return HalfState.pending;
  if (since == null ||
      date.isBefore(DateTime(since.year, since.month, since.day))) {
    return HalfState.off;
  }
  final slot = '${_weekdays[date.weekday - 1]}_${evening ? 'pm' : 'am'}';
  if (shifts.isNotEmpty && !shifts.contains(slot)) return HalfState.off;
  return HalfState.absent;
}
