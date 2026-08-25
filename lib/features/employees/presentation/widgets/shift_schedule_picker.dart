import 'package:flutter/material.dart';

/// أيام الأسبوع بترتيب الأسبوع الجزائري (السبت أول يوم عمل).
const List<({String key, String label})> kWeekDays = [
  (key: 'sat', label: 'السبت'),
  (key: 'sun', label: 'الأحد'),
  (key: 'mon', label: 'الاثنين'),
  (key: 'tue', label: 'الثلاثاء'),
  (key: 'wed', label: 'الأربعاء'),
  (key: 'thu', label: 'الخميس'),
  (key: 'fri', label: 'الجمعة'),
];

/// جدول دوام العامل: كل يوم مقسوم إلى صباح ومساء.
///
/// العامل قد يعمل نصف يوم، فلا يكفي «يعمل / لا يعمل» لليوم كله. صاحب
/// المحل يضع هنا برنامج الأسبوع، وكل فترة تُخزَّن كنصّ `'sat_am'`.
class ShiftSchedulePicker extends StatelessWidget {
  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;

  const ShiftSchedulePicker({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  void _toggle(String slot) {
    final next = {...selected};
    if (!next.remove(slot)) next.add(slot);
    onChanged(next);
  }

  void _toggleDay(String day) {
    final am = '${day}_am';
    final pm = '${day}_pm';
    final next = {...selected};
    if (next.contains(am) && next.contains(pm)) {
      next..remove(am)..remove(pm);
    } else {
      next..add(am)..add(pm);
    }
    onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final half = selected.length / 2;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text('برنامج الدوام الأسبوعي:',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFA2829F).withOpacity(0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                selected.isEmpty
                    ? 'بلا برنامج'
                    : '${half.toStringAsFixed(half == half.roundToDouble() ? 0 : 1)} يوم/أسبوع',
                style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFA2829F)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        const Text('اضغط اسم اليوم لتحديد اليوم كاملاً، أو اختر فترة واحدة '
            'لنصف يوم.',
            style: TextStyle(fontSize: 10.5, color: Colors.grey)),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: Colors.grey.shade300),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              for (int i = 0; i < kWeekDays.length; i++)
                Container(
                  decoration: BoxDecoration(
                    border: i == kWeekDays.length - 1
                        ? null
                        : Border(
                            bottom: BorderSide(color: Colors.grey.shade200)),
                  ),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () => _toggleDay(kWeekDays[i].key),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(kWeekDays[i].label,
                                style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600)),
                          ),
                        ),
                      ),
                      _slot(kWeekDays[i].key, 'am', 'صباح', Icons.wb_sunny_outlined),
                      const SizedBox(width: 6),
                      _slot(kWeekDays[i].key, 'pm', 'مساء', Icons.nightlight_outlined),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _slot(String day, String period, String label, IconData icon) {
    final slot = '${day}_$period';
    final on = selected.contains(slot);
    final color =
        period == 'am' ? const Color(0xFFC6A449) : const Color(0xFF6A5C8C);

    return InkWell(
      onTap: () => _toggle(slot),
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: on ? color : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: on ? color : Colors.grey.shade300),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: on ? Colors.white : Colors.grey),
            const SizedBox(width: 4),
            Text(label,
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: on ? Colors.white : Colors.grey)),
          ],
        ),
      ),
    );
  }
}

/// عرض مختصر للبرنامج في بطاقة العامل.
String describeShifts(List<String> shifts) {
  if (shifts.isEmpty) return 'بلا برنامج محدّد';
  final parts = <String>[];
  for (final d in kWeekDays) {
    final am = shifts.contains('${d.key}_am');
    final pm = shifts.contains('${d.key}_pm');
    if (!am && !pm) continue;
    if (am && pm) {
      parts.add(d.label);
    } else {
      parts.add('${d.label} (${am ? 'صباح' : 'مساء'})');
    }
  }
  return parts.join(' · ');
}
