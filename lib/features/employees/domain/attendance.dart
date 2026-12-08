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

/// مدّة اليوم ونصف اليوم بالساعات، يضبطها المالك في الإعدادات.
///
/// [fullDay] = 0 ⇒ القاعدة معطّلة: يُحسب الحضور بالصباح والمساء كما كان.
class WorkHours {
  final double fullDay;
  final double halfDay;

  const WorkHours({this.fullDay = 0, this.halfDay = 0});

  bool get enabled => fullDay > 0;

  /// كم يوماً تساوي هذه المدّة: 1 أو 0.5 أو 0.
  double credit(Duration worked) {
    if (!enabled) return 0;
    final hours = worked.inMinutes / 60;
    if (hours >= fullDay) return 1;
    if (halfDay > 0 && halfDay < fullDay && hours >= halfDay) return 0.5;
    return 0;
  }
}

/// نهاية الحصّة في الحساب: خروجها، أو «الآن» إن كانت مفتوحة اليوم.
///
/// حصّة مفتوحة من يوم مضى (نسي العامل تمرير الخروج) لا تُحسب حتى يُسجَّل
/// خروجها يدوياً، كي لا تُعدّ ساعات لم يعملها.
DateTime? _end(AttendanceSession s, DateTime now) {
  final out = s.checkOut;
  if (out != null) return out;
  final sameDay = s.checkIn.year == now.year &&
      s.checkIn.month == now.month &&
      s.checkIn.day == now.day;
  return sameDay ? now : null;
}

Duration _between(DateTime from, DateTime to) =>
    to.isAfter(from) ? to.difference(from) : Duration.zero;

/// مجموع مدّة العمل في يوم.
Duration workedTime(AttendanceDay? day, DateTime now) {
  var total = Duration.zero;
  for (final s in day?.sessions ?? const <AttendanceSession>[]) {
    final end = _end(s, now);
    if (end != null) total += _between(s.checkIn, end);
  }
  return total;
}

/// المدّة قبل بداية المساء وبعدها، لمعرفة أيّ نصف يُحسب في نصف اليوم.
(Duration, Duration) _splitWorked(AttendanceDay day, DateTime now) {
  var am = Duration.zero;
  var pm = Duration.zero;
  for (final s in day.sessions) {
    final end = _end(s, now);
    if (end == null) continue;
    final noon = DateTime(
        s.checkIn.year, s.checkIn.month, s.checkIn.day, kEveningStartHour);
    final cut = s.checkIn.isAfter(noon) ? s.checkIn : noon;
    am += _between(s.checkIn, end.isBefore(noon) ? end : noon);
    pm += _between(cut, end);
  }
  return (am, pm);
}

/// أيّ نصفي اليوم يُحسبان حضوراً.
///
/// بلا قاعدة ساعات: من حضر في الفترة. بالقاعدة: يوم كامل ⇒ النصفان،
/// نصف يوم ⇒ النصف الذي عمل فيه أكثر، وأقلّ من ذلك ⇒ لا شيء.
({bool morning, bool evening}) presence(
    AttendanceDay? day, WorkHours hours, DateTime now) {
  if (day == null) return (morning: false, evening: false);
  if (!hours.enabled) return (morning: day.morning, evening: day.evening);
  final credit = hours.credit(workedTime(day, now));
  if (credit >= 1) return (morning: true, evening: true);
  if (credit <= 0) return (morning: false, evening: false);
  final (am, pm) = _splitWorked(day, now);
  return am >= pm
      ? (morning: true, evening: false)
      : (morning: false, evening: true);
}

/// «7:30» — ساعات ودقائق.
String formatWorked(Duration d) =>
    '${d.inHours}:${(d.inMinutes % 60).toString().padLeft(2, '0')}';

enum HalfState { present, absent, off, pending }

/// حالة نصف يوم في التقويم.
///
/// [hours] تقرّر متى يُعدّ النصف حضوراً (انظر [presence]).
/// الغياب لا يُحسب قبل [since] (تاريخ إصدار البطاقة)، ولا في فترة خارج
/// برنامج العامل، ولا في اليوم الجاري لأنه لم ينتهِ.
HalfState halfState({
  required DateTime date,
  required bool evening,
  required AttendanceDay? day,
  required List<String> shifts,
  required DateTime now,
  required DateTime? since,
  WorkHours hours = const WorkHours(),
}) {
  final p = presence(day, hours, now);
  if (evening ? p.evening : p.morning) return HalfState.present;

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
