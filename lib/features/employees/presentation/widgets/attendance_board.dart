import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../auth/domain/models/user_model.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../inventory/domain/models/product_model.dart';
import '../../../inventory/presentation/providers/inventory_provider.dart';
import '../../../inventory/utils/print_helper.dart';
import '../../../settings/data/settings_repository.dart';
import '../../data/attendance_repository.dart';
import '../../data/employee_repository.dart';
import '../../domain/attendance.dart';

const _present = Color(0xFF10B981);
const _absent = Color(0xFFEF4444);
const _neutral = Color(0xFFF0EBE2);
const _dayNames = [
  'سبت', 'أحد', 'إثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة', //
];
const _monthNames = [
  'جانفي', 'فيفري', 'مارس', 'أفريل', 'ماي', 'جوان',
  'جويلية', 'أوت', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر', //
];

String _time(DateTime? t) => t == null ? '—' : DateFormat('HH:mm').format(t);

/// «8» أو «7.5».
String _h(double v) => v.toStringAsFixed(v == v.roundToDouble() ? 0 : 1);

/// حضور العمال: تقويم شهري، كل يوم نصفان (صباح فوق، مساء تحت).
class AttendanceBoard extends ConsumerStatefulWidget {
  const AttendanceBoard({super.key});

  @override
  ConsumerState<AttendanceBoard> createState() => _AttendanceBoardState();
}

class _AttendanceBoardState extends ConsumerState<AttendanceBoard> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  String? _open;

  void _shift(int delta) =>
      setState(() => _month = DateTime(_month.year, _month.month + delta));

  @override
  Widget build(BuildContext context) {
    final employees = ref.watch(employeesListProvider).value ?? const [];
    final days =
        ref.watch(attendanceMonthProvider(monthKey(_month))).value ?? const [];
    final today = ref
            .watch(attendanceMonthProvider(monthKey(DateTime.now())))
            .value ??
        const [];
    final todayKey = dayKey(DateTime.now());
    final here = today
        .where((d) => d.date == todayKey && d.sessions.isNotEmpty)
        .map((d) => d.employeeId)
        .toSet();
    final isCurrent = monthKey(_month) == monthKey(DateTime.now());
    final hours = ref.watch(workHoursProvider);

    if (employees.isEmpty) {
      return const Center(child: Text('أضف عاملاً أولاً'));
    }

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(
          'حاضر اليوم: ${employees.where((e) => here.contains(e.uid)).length} من ${employees.length}',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Card(
          child: Row(
            children: [
              IconButton(
                  icon: const Icon(Icons.chevron_left),
                  tooltip: 'الشهر السابق',
                  onPressed: () => _shift(-1)),
              Expanded(
                child: Text(
                  '${_monthNames[_month.month - 1]} ${_month.year}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
              IconButton(
                  icon: const Icon(Icons.chevron_right),
                  tooltip: 'الشهر التالي',
                  onPressed: isCurrent ? null : () => _shift(1)),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(
            'النصف العلوي صباح، والسفلي مساء. مرّر بطاقة العامل على القارئ '
            'للدخول، ومرّة ثانية للخروج.'
            '${hours.enabled ? '\nاليوم الكامل ${_h(hours.fullDay)} ساعات'
                '${hours.halfDay > 0 && hours.halfDay < hours.fullDay ? '، ونصف اليوم ${_h(hours.halfDay)}' : ''}'
                ' (من الإعدادات).' : ''}',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ),
        for (final e in employees)
          _card(e, {
            for (final d in days)
              if (d.employeeId == e.uid) d.date: d,
          }, today.where((d) => d.employeeId == e.uid && d.date == todayKey),
              hours),
      ],
    );
  }

  Widget _card(UserModel e, Map<String, AttendanceDay> days,
      Iterable<AttendanceDay> todayDays, WorkHours hours) {
    final todayDay = todayDays.firstOrNull;
    final (status, color) = todayDay == null || todayDay.sessions.isEmpty
        ? ('لم يحضر', Colors.grey)
        : todayDay.open != null
            ? ('حاضر', _present)
            : ('خرج', Colors.blueGrey);

    final now = DateTime.now();
    final count = DateUtils.getDaysInMonth(_month.year, _month.month);
    var presentHalves = 0;
    var absentHalves = 0;
    var worked = Duration.zero;
    final cells = <Widget>[];
    // الأسبوع يبدأ بالسبت.
    final blanks = (_month.weekday - DateTime.saturday + 7) % 7;
    for (var i = 0; i < blanks; i++) {
      cells.add(const SizedBox.shrink());
    }
    for (var n = 1; n <= count; n++) {
      final date = DateTime(_month.year, _month.month, n);
      final day = days[dayKey(date)];
      HalfState half(bool evening) => halfState(
            date: date,
            evening: evening,
            day: day,
            shifts: e.shifts,
            now: now,
            since: e.badgeSince,
            hours: hours,
          );
      final am = half(false);
      final pm = half(true);
      for (final s in [am, pm]) {
        if (s == HalfState.present) presentHalves++;
        if (s == HalfState.absent) absentHalves++;
      }
      final dayWorked = workedTime(day, now);
      worked += dayWorked;
      cells.add(_cell(e, date, day, am, pm, DateUtils.isSameDay(date, now),
          hours.enabled && dayWorked > Duration.zero ? dayWorked : null,
          hours));
    }

    final presentDays = presentHalves / 2;
    final wage = e.salaryType == 'daily' ? presentDays * e.salary : e.salary;
    String num_(double v) => v.toStringAsFixed(v == v.roundToDouble() ? 0 : 1);

    return Card(
      child: Column(
        children: [
          ListTile(
            title: Text(e.name,
                style: const TextStyle(
                    fontWeight: FontWeight.bold, fontSize: 18)),
            subtitle: Text('أيام هذا الشهر: ${num_(presentDays)}'
                '${hours.enabled ? '  •  ساعات: ${formatWorked(worked)}' : ''}'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Chip(
                    label: Text(status,
                        style: TextStyle(
                            color: color, fontWeight: FontWeight.bold))),
                IconButton(
                  icon: const Icon(Icons.badge_outlined),
                  tooltip: 'بطاقة الباركود',
                  onPressed: () => _showBadge(e),
                ),
                Icon(_open == e.uid ? Icons.expand_less : Icons.expand_more),
              ],
            ),
            onTap: () => setState(() => _open = _open == e.uid ? null : e.uid),
          ),
          if (_open == e.uid)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          for (final name in _dayNames)
                            Expanded(
                              child: Text(name,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.blueGrey)),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      GridView.count(
                        crossAxisCount: 7,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 5,
                        crossAxisSpacing: 5,
                        children: cells,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          _stat('حضور', num_(presentDays), _present),
                          if (hours.enabled)
                            _stat('ساعات', formatWorked(worked),
                                Colors.indigo),
                          _stat('غياب', num_(absentHalves / 2), _absent),
                          _stat('الأجر', '${wage.toStringAsFixed(0)} DA',
                              Colors.blueGrey),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _cell(UserModel e, DateTime date, AttendanceDay? day, HalfState am,
      HalfState pm, bool isToday, Duration? worked, WorkHours hours) {
    Color fill(HalfState s) => switch (s) {
          HalfState.present => _present,
          HalfState.absent => _absent,
          _ => isToday ? Colors.white : _neutral,
        };
    final coloured = [am, pm]
        .any((s) => s == HalfState.present || s == HalfState.absent);
    TextStyle label(double size) => TextStyle(
          fontSize: size,
          fontWeight: FontWeight.bold,
          color: coloured ? Colors.white : Colors.blueGrey,
          shadows: coloured
              ? const [Shadow(blurRadius: 3, color: Colors.black54)]
              : null,
        );

    return InkWell(
      onTap: () => _showDay(e, date, day, hours),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        foregroundDecoration: isToday
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.amber, width: 2.5))
            : null,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: ColoredBox(color: fill(am))),
                  Container(height: 1.5, color: Colors.white),
                  Expanded(child: ColoredBox(color: fill(pm))),
                ],
              ),
              Padding(
                padding: const EdgeInsets.all(2),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${date.day}', style: label(14)),
                      if (worked != null)
                        Text(formatWorked(worked), style: label(9)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stat(String label, String value, Color color) => Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: [
              Text(label, style: TextStyle(color: color, fontSize: 12)),
              Text(value,
                  style: TextStyle(
                      color: color,
                      fontSize: 18,
                      fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      );

  void _showDay(
      UserModel e, DateTime date, AttendanceDay? day, WorkHours hours) {
    final now = DateTime.now();
    final forgotten = [
      for (final s in day?.sessions ?? const <AttendanceSession>[])
        if (s.checkOut == null && !DateUtils.isSameDay(s.checkIn, now)) s,
    ];
    final worked = workedTime(day, now);
    final credit = hours.credit(worked);

    Widget half(String title, IconData icon, bool evening) {
      final sessions = (day?.sessions ?? const <AttendanceSession>[])
          .where((s) => evening ? s.coversEvening : s.coversMorning)
          .toList();
      return ListTile(
        leading: Icon(icon),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(
          sessions.isEmpty
              ? 'لا حضور'
              : sessions
                  .map((s) =>
                      'دخول ${_time(s.checkIn)}  •  خروج ${_time(s.checkOut)}')
                  .join('\n'),
        ),
      );
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${e.name} — ${dayKey(date)}',
            style: const TextStyle(fontSize: 16)),
        content: SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              half('صباح', Icons.wb_sunny_outlined, false),
              half('مساء', Icons.nightlight_outlined, true),
              if (hours.enabled && day != null && day.sessions.isNotEmpty)
                ListTile(
                  leading: const Icon(Icons.timer_outlined),
                  title: Text('مدّة العمل: ${formatWorked(worked)}',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(credit >= 1
                      ? 'يُحسب يوماً كاملاً'
                      : credit > 0
                          ? 'يُحسب نصف يوم'
                          : 'أقلّ من نصف يوم — لا يُحسب'),
                ),
              for (final s in forgotten)
                ListTile(
                  leading: const Icon(Icons.warning_amber, color: Colors.orange),
                  title: Text('دخل ${_time(s.checkIn)} ولم يُسجَّل خروجه'),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('لا تُحسب ساعاتها حتى تسجّل الخروج'),
                      const SizedBox(height: 6),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.logout, size: 18),
                        label: const Text('تسجيل الخروج'),
                        onPressed: () => _checkOut(day!, s, hours),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
        ],
      ),
    );
  }

  /// يختار المالك ساعة خروج حصّة نُسي خروجها، ثم يحفظها.
  Future<void> _checkOut(
      AttendanceDay day, AttendanceSession session, WorkHours hours) async {
    final guess = session.checkIn.add(Duration(
        minutes: ((hours.enabled ? hours.fullDay : 8) * 60).round()));
    final picked = await showTimePicker(
      context: context,
      helpText: 'ساعة الخروج',
      initialTime: TimeOfDay.fromDateTime(
          DateUtils.isSameDay(guess, session.checkIn)
              ? guess
              : DateTime(session.checkIn.year, session.checkIn.month,
                  session.checkIn.day, 23, 59)),
    );
    if (picked == null || !mounted) return;
    final out = DateTime(session.checkIn.year, session.checkIn.month,
        session.checkIn.day, picked.hour, picked.minute);
    final storeId = ref.read(storeIdProvider) ?? '';
    final messenger = ScaffoldMessenger.of(context);
    if (storeId.isEmpty) return;
    if (!out.isAfter(session.checkIn)) {
      messenger.showSnackBar(const SnackBar(
          content: Text('ساعة الخروج يجب أن تكون بعد ساعة الدخول'),
          backgroundColor: Colors.red));
      return;
    }
    setCheckOut(storeId, day, session, out);
    Navigator.of(context).pop();
    messenger.showSnackBar(SnackBar(
        content: Text('سُجّل الخروج ${_time(out)} ✓'),
        backgroundColor: Colors.green));
  }

  /// بطاقة العامل: تُعرض وتُطبع على ملصق الباركود.
  Future<void> _showBadge(UserModel e) async {
    var code = e.badgeCode;
    if (code.isEmpty) {
      final taken = {
        for (final Product p
            in ref.read(allProductsProvider).value ?? const <Product>[])
          p.barcode,
        for (final other
            in ref.read(employeesListProvider).value ?? const <UserModel>[])
          other.badgeCode,
      };
      code = await ref.read(employeeRepositoryProvider).issueBadge(e.uid, taken);
    }
    if (!mounted) return;

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(e.name, textAlign: TextAlign.center),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 260,
              height: 100,
              child: BarcodeWidget(barcode: Barcode.code128(), data: code),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
          ElevatedButton.icon(
            icon: const Icon(Icons.print),
            label: const Text('طباعة البطاقة'),
            onPressed: () => PrintHelper.printBarcodeTicket(
              Product(
                id: e.uid,
                name: e.name,
                barcode: code,
                purchasePrice: 0,
                sellPrice: 0,
                quantity: 0,
                minQuantity: 0,
              ),
              settings: ref.read(printSettingsProvider).copyWith(
                    ticketShowPrice: false,
                    ticketShowStoreName: true,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
