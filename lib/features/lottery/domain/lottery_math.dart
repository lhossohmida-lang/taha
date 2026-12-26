import 'dart:math';

/// مفتاح مقارنة الأسماء: «أمينة» و«امينة » و«AMINA» و«amina» اسم واحد عند عدّ
/// الحظوظ. لا نوحّد التاء المربوطة والهاء حتى لا ندمج اسمين مختلفين.
String nameKey(String name) {
  var s = name.trim().toLowerCase();
  s = s.replaceAll(RegExp('[ً-ْـ]'), ''); // تشكيل وتطويل
  s = s.replaceAll(RegExp('[أإآ]'), 'ا'); // أ إ آ ← ا
  s = s.replaceAll('ى', 'ي'); // ى ← ي
  return s.replaceAll(RegExp(r'\s+'), ' ');
}

/// مشاركة واحدة = مشتريات واحدة (أياً كان نوعها) سُجّل لها اسم زبون.
class LotteryEntry {
  final String id;
  final String name;

  /// نوع الطلب: نقدًا / كريدي / فارسمون.
  final String method;
  final double total;
  final DateTime at;

  /// رقم هاتف الزبون (فارغ في المشاركات القديمة فقط). لا يظهر على العجلة ولا على بطاقة الفائز إلا
  /// بعد قلبها.
  final String phone;

  const LotteryEntry({
    required this.id,
    required this.name,
    required this.method,
    required this.total,
    required this.at,
    this.phone = '',
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'method': method,
    'total': total,
    'at': at.toIso8601String(),
    if (phone.isNotEmpty) 'phone': phone,
  };

  factory LotteryEntry.fromMap(Map<String, dynamic> map) => LotteryEntry(
    id: '${map['id'] ?? ''}',
    name: '${map['name'] ?? ''}'.trim(),
    method: '${map['method'] ?? ''}',
    total: (map['total'] is num) ? (map['total'] as num).toDouble() : 0,
    at: DateTime.tryParse('${map['at'] ?? ''}') ?? DateTime.now(),
    phone: '${map['phone'] ?? ''}'.trim(),
  );
}

/// اسم واحد وعدد مشاركاته (حظوظه).
class LotteryRow {
  final String name;
  final int tickets;

  /// آخر رقم هاتف سُجّل لهذا الاسم (فارغ إن لم يُسجَّل أي رقم).
  final String phone;
  const LotteryRow(this.name, this.tickets, [this.phone = '']);

  bool get hasPhone => phone.isNotEmpty;
}

/// يجمع المشاركات بالاسم: الأكثر مشاركة أولاً، ثم حسب أول ظهور.
/// يُعرض الاسم بكتابته الأولى.
List<LotteryRow> groupTickets(List<LotteryEntry> entries) {
  final names = <String, String>{};
  final counts = <String, int>{};
  final phones = <String, String>{};
  for (final e in entries) {
    final key = nameKey(e.name);
    if (key.isEmpty) continue;
    names.putIfAbsent(key, () => e.name);
    counts[key] = (counts[key] ?? 0) + 1;
    // المشاركات بترتيب تسجيلها: آخر رقم مكتوب هو الأحدث.
    if (e.phone.isNotEmpty) phones[key] = e.phone;
  }
  final keys = names.keys.toList();
  final order = {for (var i = 0; i < keys.length; i++) keys[i]: i};
  keys.sort((a, b) {
    final byCount = counts[b]!.compareTo(counts[a]!);
    return byCount != 0 ? byCount : order[a]!.compareTo(order[b]!);
  });
  return [
    for (final k in keys) LotteryRow(names[k]!, counts[k]!, phones[k] ?? ''),
  ];
}

/// نتيجة سحب.
class LotteryWinner {
  final String name;

  /// رقم الفائز إن سُجّل (يظهر فقط حين تُقلب بطاقته).
  final String phone;

  /// عدد مشاركات الفائز.
  final int tickets;

  /// كل المشاركات في القرعة، وعدد الأسماء المختلفة.
  final int totalTickets;
  final int participants;
  final DateTime at;

  const LotteryWinner({
    required this.name,
    this.phone = '',
    required this.tickets,
    required this.totalTickets,
    required this.participants,
    required this.at,
  });

  Map<String, dynamic> toMap() => {
    'name': name,
    if (phone.isNotEmpty) 'phone': phone,
    'tickets': tickets,
    'totalTickets': totalTickets,
    'participants': participants,
    'at': at.toIso8601String(),
  };

  factory LotteryWinner.fromMap(Map<String, dynamic> map) => LotteryWinner(
    name: '${map['name'] ?? ''}',
    phone: '${map['phone'] ?? ''}'.trim(),
    tickets: (map['tickets'] ?? 1).toInt(),
    totalTickets: (map['totalTickets'] ?? 0).toInt(),
    participants: (map['participants'] ?? 0).toInt(),
    at: DateTime.tryParse('${map['at'] ?? ''}') ?? DateTime.now(),
  );
}

/// يختار فائزاً عشوائياً: كل مشاركة لها الحظ نفسه، فمن اشترى مرتين له حظّان.
/// يرجع `null` إن لم تكن هناك مشاركات.
LotteryWinner? drawWinner(
  List<LotteryEntry> entries,
  Random random, {
  DateTime? now,
}) {
  final picked = pickWinners(entries, 1, random, now: now);
  return picked.isEmpty ? null : picked.single;
}

/// يختار [count] فائزين مختلفين (لا يفوز اسم مرتين في السحبة نفسها).
///
/// كل مشاركة لها الحظ نفسه، فمن اشترى مرتين له حظّان. الأسماء في [exclude]
/// (فائزو سحبات سابقة مثلاً) لا تدخل السحب. يرجع أقل من [count] إن لم يبق
/// مشاركون كفاية.
List<LotteryWinner> pickWinners(
  List<LotteryEntry> entries,
  int count,
  Random random, {
  Iterable<String> exclude = const [],
  DateTime? now,
}) {
  final valid = entries.where((e) => nameKey(e.name).isNotEmpty).toList();
  final rows = groupTickets(valid);
  final rowByKey = {for (final r in rows) nameKey(r.name): r};
  final taken = {for (final n in exclude) nameKey(n)};
  final at = now ?? DateTime.now();
  final winners = <LotteryWinner>[];
  while (winners.length < count) {
    final pool = valid.where((e) => !taken.contains(nameKey(e.name))).toList();
    if (pool.isEmpty) break;
    final picked = pool[random.nextInt(pool.length)];
    final key = nameKey(picked.name);
    taken.add(key);
    final row = rowByKey[key]!;
    winners.add(
      LotteryWinner(
        name: row.name,
        phone: row.phone,
        tickets: row.tickets,
        totalTickets: valid.length,
        participants: rows.length,
        at: at,
      ),
    );
  }
  return winners;
}

/// سحبة واحدة (قد تُخرج أكثر من فائز).
class LotteryDrawRecord {
  final String id;
  final DateTime at;
  final List<LotteryWinner> winners;

  const LotteryDrawRecord({
    required this.id,
    required this.at,
    required this.winners,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'at': at.toIso8601String(),
    'winners': [for (final w in winners) w.toMap()],
  };

  factory LotteryDrawRecord.fromMap(Map<String, dynamic> map) {
    final at = DateTime.tryParse('${map['at'] ?? ''}') ?? DateTime.now();
    return LotteryDrawRecord(
      id: '${map['id'] ?? ''}',
      at: at,
      winners: (map['winners'] as List? ?? [])
          .whereType<Map>()
          .map((w) => LotteryWinner.fromMap(Map<String, dynamic>.from(w)))
          .where((w) => w.name.trim().isNotEmpty)
          .toList(),
    );
  }
}

/// حالة القرعة الحالية (وثيقة واحدة لكل محل).
class LotterySession {
  /// وضع القرعة مشغَّل: يُطلب اسم الزبون ورقمه مع كل مشتريات.
  final bool active;
  final DateTime? startedAt;
  final List<LotteryEntry> entries;

  /// كل السحبات منذ بداية هذه القرعة، الأقدم أولاً.
  final List<LotteryDrawRecord> draws;

  const LotterySession({
    this.active = false,
    this.startedAt,
    this.entries = const [],
    this.draws = const [],
  });

  static const idle = LotterySession();

  /// آخر سحبة (أو `null`).
  LotteryDrawRecord? get lastDraw => draws.isEmpty ? null : draws.last;

  /// فائز آخر سحبة (للتوافق مع الواجهة القديمة).
  LotteryWinner? get winner {
    final last = lastDraw;
    return last == null || last.winners.isEmpty ? null : last.winners.first;
  }

  /// يوجد نتيجة سابقة يمكن عرضها.
  bool get hasResult => winner != null;

  /// كل من فاز في هذه القرعة.
  List<String> get previousWinners => [
    for (final d in draws)
      for (final w in d.winners) w.name,
  ];

  factory LotterySession.fromMap(Map<String, dynamic>? map) {
    if (map == null) return idle;
    final draws = (map['draws'] as List? ?? [])
        .whereType<Map>()
        .map((d) => LotteryDrawRecord.fromMap(Map<String, dynamic>.from(d)))
        .toList();
    // الإصدار السابق كان يحفظ فائزاً واحداً في `winner`.
    if (draws.isEmpty && map['winner'] is Map) {
      final w = LotteryWinner.fromMap(Map<String, dynamic>.from(map['winner']));
      if (w.name.trim().isNotEmpty) {
        draws.add(LotteryDrawRecord(id: 'legacy', at: w.at, winners: [w]));
      }
    }
    return LotterySession(
      active: map['active'] == true,
      startedAt: DateTime.tryParse('${map['startedAt'] ?? ''}'),
      entries: (map['entries'] as List? ?? [])
          .whereType<Map>()
          .map((e) => LotteryEntry.fromMap(Map<String, dynamic>.from(e)))
          .toList(),
      draws: draws,
    );
  }
}

/// جزء من العجلة: اسم وحصّته من الدائرة (بقدر عدد مشاركاته).
class WheelSegment {
  final String name;

  /// بداية الجزء ونهايته كنسبة من الدورة الكاملة (0..1)، باتجاه عقارب الساعة
  /// ابتداءً من الأعلى.
  final double start;
  final double sweep;
  const WheelSegment(this.name, this.start, this.sweep);

  double get end => start + sweep;
  double get middle => start + sweep / 2;
}

/// يقسّم العجلة على المشاركين: من له مشاركتان يأخذ ضعف مساحة من له واحدة.
List<WheelSegment> wheelSegments(List<LotteryRow> rows) {
  final total = rows.fold<int>(0, (s, r) => s + r.tickets);
  if (total == 0) return const [];
  var start = 0.0;
  final out = <WheelSegment>[];
  for (final r in rows) {
    final sweep = r.tickets / total;
    out.add(WheelSegment(r.name, start, sweep));
    start += sweep;
  }
  return out;
}

/// الدوران (بالدورات) الذي يُوقف العجلة والمؤشّر (في الأعلى) على جزء [winner].
///
/// يبدأ من [from] ويضيف [turns] دورات كاملة على الأقل، ثم يقف في نقطة عشوائية
/// داخل جزء الفائز (لا على حافّته) حتى لا تبدو النتيجة مصطنعة.
double wheelTarget(
  List<WheelSegment> segments,
  String winner,
  double from,
  Random random, {
  int turns = 6,
}) {
  final key = nameKey(winner);
  final seg = segments.firstWhere(
    (s) => nameKey(s.name) == key,
    orElse: () => segments.first,
  );
  // نقطة داخل الجزء بعيدة عن الحافتين.
  final point = seg.start + seg.sweep * (0.2 + 0.6 * random.nextDouble());
  // العجلة تدور مع عقارب الساعة؛ النقطة p تصل إلى المؤشّر حين يكون
  // الدوران ≡ 1 - p (بالدورات).
  final want = (1 - point) % 1;
  final base = from.floorToDouble() + turns;
  var target = base + want;
  if (target - from < turns) target += 1;
  return target;
}

/// أي جزء تحت المؤشّر بعد دوران [rotation] (بالدورات)؟
WheelSegment? segmentAtPointer(List<WheelSegment> segments, double rotation) {
  if (segments.isEmpty) return null;
  final p = (1 - (rotation % 1)) % 1;
  for (final s in segments) {
    if (p >= s.start && p < s.end) return s;
  }
  return segments.last;
}
