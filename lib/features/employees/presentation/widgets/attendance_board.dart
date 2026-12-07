import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../auth/domain/models/user_model.dart';
import '../../../inventory/domain/models/product_model.dart';
import '../../../inventory/presentation/providers/inventory_provider.dart';
import '../../../inventory/utils/print_helper.dart';
import '../../../settings/data/settings_repository.dart';
import '../../../settings/domain/models/print_settings.dart';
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
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 6),
          child: Text(
            'النصف العلوي صباح، والسفلي مساء. مرّر بطاقة العامل على القارئ '
            'للدخول، ومرّة ثانية للخروج.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ),
        for (final e in employees)
          _card(e, {
            for (final d in days)
              if (d.employeeId == e.uid) d.date: d,
          }, today.where((d) => d.employeeId == e.uid && d.date == todayKey)),
      ],
    );
  }

  Widget _card(UserModel e, Map<String, AttendanceDay> days,
      Iterable<AttendanceDay> todayDays) {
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
          );
      final am = half(false);
      final pm = half(true);
      for (final s in [am, pm]) {
        if (s == HalfState.present) presentHalves++;
        if (s == HalfState.absent) absentHalves++;
      }
      cells.add(_cell(e, date, day, am, pm, DateUtils.isSameDay(date, now)));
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
            subtitle: Text('أيام هذا الشهر: ${num_(presentDays)}'),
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
      HalfState pm, bool isToday) {
    Color fill(HalfState s) => switch (s) {
          HalfState.present => _present,
          HalfState.absent => _absent,
          _ => isToday ? Colors.white : _neutral,
        };
    final coloured = [am, pm]
        .any((s) => s == HalfState.present || s == HalfState.absent);

    return InkWell(
      onTap: () => _showDay(e, date, day),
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
              Center(
                child: Text(
                  '${date.day}',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: coloured ? Colors.white : Colors.blueGrey,
                    shadows: coloured
                        ? const [Shadow(blurRadius: 3, color: Colors.black54)]
                        : null,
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

  void _showDay(UserModel e, DateTime date, AttendanceDay? day) {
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
