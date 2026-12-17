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

  const LotteryEntry({
    required this.id,
    required this.name,
    required this.method,
    required this.total,
    required this.at,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'method': method,
        'total': total,
        'at': at.toIso8601String(),
      };

  factory LotteryEntry.fromMap(Map<String, dynamic> map) => LotteryEntry(
        id: '${map['id'] ?? ''}',
        name: '${map['name'] ?? ''}'.trim(),
        method: '${map['method'] ?? ''}',
        total: (map['total'] ?? 0).toDouble(),
        at: DateTime.tryParse('${map['at'] ?? ''}') ?? DateTime.now(),
      );
}

/// اسم واحد وعدد مشاركاته (حظوظه).
class LotteryRow {
  final String name;
  final int tickets;
  const LotteryRow(this.name, this.tickets);
}

/// يجمع المشاركات بالاسم: الأكثر مشاركة أولاً، ثم حسب أول ظهور.
/// يُعرض الاسم بكتابته الأولى.
List<LotteryRow> groupTickets(List<LotteryEntry> entries) {
  final names = <String, String>{};
  final counts = <String, int>{};
  for (final e in entries) {
    final key = nameKey(e.name);
    if (key.isEmpty) continue;
    names.putIfAbsent(key, () => e.name);
    counts[key] = (counts[key] ?? 0) + 1;
  }
  final keys = names.keys.toList();
  final order = {for (var i = 0; i < keys.length; i++) keys[i]: i};
  keys.sort((a, b) {
    final byCount = counts[b]!.compareTo(counts[a]!);
    return byCount != 0 ? byCount : order[a]!.compareTo(order[b]!);
  });
  return [for (final k in keys) LotteryRow(names[k]!, counts[k]!)];
}

/// نتيجة سحب.
class LotteryWinner {
  final String name;

  /// عدد مشاركات الفائز.
  final int tickets;

  /// كل المشاركات في القرعة، وعدد الأسماء المختلفة.
  final int totalTickets;
  final int participants;
  final DateTime at;

  const LotteryWinner({
    required this.name,
    required this.tickets,
    required this.totalTickets,
    required this.participants,
    required this.at,
  });

  Map<String, dynamic> toMap() => {
        'name': name,
        'tickets': tickets,
        'totalTickets': totalTickets,
        'participants': participants,
        'at': at.toIso8601String(),
      };

  factory LotteryWinner.fromMap(Map<String, dynamic> map) => LotteryWinner(
        name: '${map['name'] ?? ''}',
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
  final valid = entries.where((e) => nameKey(e.name).isNotEmpty).toList();
  if (valid.isEmpty) return null;
  final picked = valid[random.nextInt(valid.length)];
  final key = nameKey(picked.name);
  return LotteryWinner(
    name: picked.name,
    tickets: valid.where((e) => nameKey(e.name) == key).length,
    totalTickets: valid.length,
    participants: groupTickets(valid).length,
    at: now ?? DateTime.now(),
  );
}

/// حالة القرعة الحالية (وثيقة واحدة لكل محل).
class LotterySession {
  /// الوضع مفعّل: يُطلب اسم الزبون مع كل مشتريات.
  final bool active;
  final DateTime? startedAt;
  final List<LotteryEntry> entries;

  /// فائز آخر قرعة أُغلقت (يبقى حتى تُفعَّل قرعة جديدة).
  final LotteryWinner? winner;

  const LotterySession({
    this.active = false,
    this.startedAt,
    this.entries = const [],
    this.winner,
  });

  static const idle = LotterySession();

  /// يوجد نتيجة سابقة يمكن عرضها.
  bool get hasResult => !active && winner != null;

  factory LotterySession.fromMap(Map<String, dynamic>? map) {
    if (map == null) return idle;
    return LotterySession(
      active: map['active'] == true,
      startedAt: DateTime.tryParse('${map['startedAt'] ?? ''}'),
      entries: (map['entries'] as List? ?? [])
          .whereType<Map>()
          .map((e) => LotteryEntry.fromMap(Map<String, dynamic>.from(e)))
          .toList(),
      winner: map['winner'] is Map
          ? LotteryWinner.fromMap(Map<String, dynamic>.from(map['winner']))
          : null,
    );
  }
}
