import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/lottery_repository.dart';
import '../../domain/lottery_math.dart';

const _gold = Color(0xFFC6A449);
const _goldDark = Color(0xFFB8860B);

/// زر القرعة في شريط نقطة البيع.
///
/// - ضغطة والقرعة مغلقة: يفعّل الوضع، فتُطلب بطاقة اسم الزبون مع كل مشتريات.
/// - ضغطة والقرعة مفعّلة: يغلق الوضع ويسحب الفائز عشوائياً (بعد تأكيد، حتى
///   لا يُسحب فائز بضغطة خاطئة).
/// - ضغطة مطوّلة والقرعة مغلقة: يعرض نتيجة آخر قرعة.
class LotteryButton extends ConsumerWidget {
  const LotteryButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(lotteryProvider).value ?? LotterySession.idle;
    final active = session.active;

    return Tooltip(
      message: active
          ? 'إغلاق القرعة واختيار الفائز'
          : session.hasResult
              ? 'تفعيل القرعة (ضغطة مطوّلة: نتيجة آخر قرعة)'
              : 'تفعيل القرعة',
      child: InkResponse(
        key: const Key('lottery-button'),
        radius: 26,
        onTap: () => active ? _close(context, ref, session) : _open(context, ref),
        onLongPress:
            session.hasResult ? () => _showLast(context, session) : null,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: active ? _gold : Colors.transparent,
                  ),
                  child: Icon(
                    Icons.card_giftcard,
                    color: active ? Colors.white : _goldDark,
                    size: 22,
                  ),
                ),
                if (active && session.entries.isNotEmpty)
                  Positioned(
                    top: -4,
                    right: -4,
                    child: Container(
                      key: const Key('lottery-count'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFA2829F),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Text(
                        '${session.entries.length}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    await ref.read(lotteryRepositoryProvider).start();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('القرعة مفعّلة — سيُطلب اسم الزبون مع كل مشتريات'),
          backgroundColor: _goldDark,
        ),
      );
  }

  Future<void> _close(
    BuildContext context,
    WidgetRef ref,
    LotterySession session,
  ) async {
    final rows = groupTickets(session.entries);
    final tickets = rows.fold<int>(0, (sum, r) => sum + r.tickets);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('إغلاق القرعة؟',
            style: TextStyle(fontWeight: FontWeight.bold)),
        content: Text(
          tickets == 0
              ? 'لا توجد مشاركات بعد. ستُغلق القرعة بلا فائز.'
              : 'سيُختار الفائز عشوائياً الآن من $tickets مشاركة '
                  '(${rows.length} زبون).',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('رجوع'),
          ),
          ElevatedButton(
            key: const Key('lottery-confirm-close'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tickets == 0 ? 'إغلاق' : 'اسحب الفائز'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      final draw = await ref.read(lotteryRepositoryProvider).draw();
      if (!context.mounted) return;
      if (draw.winner == null) {
        messenger.showSnackBar(
          const SnackBar(content: Text('أُغلقت القرعة بلا مشاركين')),
        );
        return;
      }
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => LotteryDrawDialog(draw: draw),
      );
    } catch (e) {
      debugPrint('lottery draw failed: $e');
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'تعذّر سحب الفائز — تحتاج اتصالاً بالإنترنت. القرعة ما زالت مفعّلة.',
          ),
          backgroundColor: Colors.red,
          duration: Duration(seconds: 6),
        ),
      );
    }
  }

  void _showLast(BuildContext context, LotterySession session) {
    showDialog<void>(
      context: context,
      builder: (_) => LotteryDrawDialog(
        draw: LotteryDraw(session.winner, session.entries),
        animate: false,
      ),
    );
  }
}

/// شريط يذكّر أن القرعة مفعّلة، وعدد المشاركات. الضغط يعرض المشاركين.
class LotteryBanner extends ConsumerWidget {
  const LotteryBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(lotteryProvider).value ?? LotterySession.idle;
    if (!session.active) return const SizedBox.shrink();
    final rows = groupTickets(session.entries);
    final tickets = rows.fold<int>(0, (sum, r) => sum + r.tickets);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        key: const Key('lottery-banner'),
        color: _gold.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => showDialog<void>(
            context: context,
            builder: (_) => LotteryParticipantsDialog(entries: session.entries),
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _gold.withValues(alpha: 0.5)),
            ),
            child: Row(
              children: [
                const Icon(Icons.card_giftcard, color: _goldDark, size: 20),
                const SizedBox(width: 10),
                const Text(
                  'القرعة مفعّلة',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: _goldDark,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tickets == 0
                        ? 'لا مشاركات بعد'
                        : '$tickets مشاركة • ${rows.length} زبون',
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                ),
                const Icon(Icons.chevron_left, color: _goldDark),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// المشاركون وعدد مشاركات كل واحد.
class LotteryParticipantsDialog extends StatelessWidget {
  final List<LotteryEntry> entries;
  const LotteryParticipantsDialog({super.key, required this.entries});

  @override
  Widget build(BuildContext context) {
    final rows = groupTickets(entries);
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text('المشاركون (${rows.length})',
          style: const TextStyle(fontWeight: FontWeight.bold)),
      content: SizedBox(
        width: 360,
        child: rows.isEmpty
            ? const Text('لا مشاركات بعد.')
            : _RowsList(rows: rows),
      ),
      actions: [
        ElevatedButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('حسناً'),
        ),
      ],
    );
  }
}

class _RowsList extends StatelessWidget {
  final List<LotteryRow> rows;
  final String? highlight;
  const _RowsList({required this.rows, this.highlight});

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 280),
      child: ListView.separated(
        shrinkWrap: true,
        itemCount: rows.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (_, i) {
          final row = rows[i];
          final isWinner =
              highlight != null && nameKey(row.name) == nameKey(highlight!);
          return ListTile(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: Icon(
              isWinner ? Icons.emoji_events : Icons.person_outline,
              color: isWinner ? _goldDark : Colors.grey,
              size: 20,
            ),
            title: Text(
              row.name,
              style: TextStyle(
                fontWeight: isWinner ? FontWeight.bold : FontWeight.normal,
              ),
            ),
            trailing: Text(
              row.tickets == 1 ? 'مشاركة' : '${row.tickets} مشاركات',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          );
        },
      ),
    );
  }
}

/// ما يختاره البائع في بطاقة القرعة. [name] فارغ = بيع بلا مشاركة.
class LotteryNameChoice {
  final String name;
  const LotteryNameChoice(this.name);
  bool get joins => name.trim().isNotEmpty;
}

/// بطاقة كتابة اسم الزبون لمشتريات في وضع القرعة.
///
/// يرجع `null` إن أُلغيت العملية (لا يُتمّ البيع)، و[LotteryNameChoice] بالاسم،
/// أو باسم فارغ إن اختار البائع إتمام البيع بلا مشاركة.
Future<LotteryNameChoice?> showLotteryNameCard(
  BuildContext context, {
  required String method,
  List<String> suggestions = const [],
}) {
  return showDialog<LotteryNameChoice>(
    context: context,
    barrierDismissible: false,
    builder: (_) => LotteryNameCard(method: method, suggestions: suggestions),
  );
}

class LotteryNameCard extends StatefulWidget {
  final String method;

  /// أسماء سبق تسجيلها في هذه القرعة، لإعادة زبونة اشترت من قبل بنقرة.
  final List<String> suggestions;

  const LotteryNameCard({
    super.key,
    required this.method,
    this.suggestions = const [],
  });

  @override
  State<LotteryNameCard> createState() => _LotteryNameCardState();
}

class _LotteryNameCardState extends State<LotteryNameCard> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('اكتب اسم الزبون، أو اضغط «بدون مشاركة»'),
        ),
      );
      return;
    }
    Navigator.pop(context, LotteryNameChoice(name));
  }

  List<String> _matches() {
    final query = nameKey(_controller.text);
    return widget.suggestions
        .where((n) => query.isEmpty || nameKey(n).contains(query))
        .take(6)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final matches = _matches();
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.card_giftcard, color: _goldDark, size: 22),
              SizedBox(width: 8),
              Text('القرعة — اسم الزبون',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            'نوع الطلب: ${widget.method}',
            style: const TextStyle(
              fontSize: 12,
              color: Colors.grey,
              fontWeight: FontWeight.normal,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('lottery-name-field'),
              controller: _controller,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submit(),
              decoration: const InputDecoration(
                labelText: 'اكتب اسم الزبون',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.person_outline),
              ),
            ),
            if (matches.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text(
                'مشاركون في هذه القرعة',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final name in matches)
                    ActionChip(
                      label: Text(name),
                      onPressed: () => setState(() {
                        _controller.value = TextEditingValue(
                          text: name,
                          selection:
                              TextSelection.collapsed(offset: name.length),
                        );
                      }),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('lottery-cancel'),
          onPressed: () => Navigator.pop(context, null),
          child: const Text('إلغاء'),
        ),
        TextButton(
          key: const Key('lottery-skip'),
          onPressed: () => Navigator.pop(context, const LotteryNameChoice('')),
          child: const Text('بدون مشاركة'),
        ),
        ElevatedButton(
          key: const Key('lottery-submit'),
          onPressed: _submit,
          child: const Text('تسجيل'),
        ),
      ],
    );
  }
}

/// إعلان الفائز: أسماء تتبدّل بسرعة ثم تبطؤ وتقف على الفائز.
///
/// الفائز مختار قبل بدء الحركة (في [LotteryRepository.draw])، والحركة للعرض فقط.
class LotteryDrawDialog extends StatefulWidget {
  final LotteryDraw draw;

  /// `false` لعرض نتيجة سابقة مباشرة بلا حركة.
  final bool animate;

  const LotteryDrawDialog({super.key, required this.draw, this.animate = true});

  @override
  State<LotteryDrawDialog> createState() => _LotteryDrawDialogState();
}

class _LotteryDrawDialogState extends State<LotteryDrawDialog> {
  static const _ticks = 22;

  late final LotteryWinner _winner = widget.draw.winner!;
  late final List<LotteryRow> _rows = groupTickets(widget.draw.entries);
  final _random = Random();
  Timer? _timer;
  int _tick = 0;
  late String _shown = _winner.name;
  late bool _done = !widget.animate || _rows.length < 2;

  @override
  void initState() {
    super.initState();
    if (!_done) {
      _shown = _rows[_random.nextInt(_rows.length)].name;
      _schedule();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _schedule() {
    // تبطؤ الحركة تدريجياً: من 70ms إلى نحو 350ms.
    final delay = Duration(milliseconds: 70 + (_tick * _tick * 0.6).round());
    _timer = Timer(delay, () {
      if (!mounted) return;
      setState(() {
        _tick++;
        if (_tick >= _ticks) {
          _finish();
          return;
        }
        String next;
        do {
          next = _rows[_random.nextInt(_rows.length)].name;
        } while (next == _shown);
        _shown = next;
        _schedule();
      });
    });
  }

  void _finish() {
    _timer?.cancel();
    _shown = _winner.name;
    _done = true;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(
              _done ? Icons.emoji_events : Icons.card_giftcard,
              size: 54,
              color: _gold,
            ),
            const SizedBox(height: 8),
            Text(
              _done ? 'الفائز في القرعة' : 'جارٍ السحب…',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 10),
            Text(
              _shown,
              key: const Key('lottery-winner'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.bold,
                color: _done ? _goldDark : Colors.black54,
              ),
            ),
            if (_done) ...[
              const SizedBox(height: 8),
              Text(
                _winner.tickets == 1
                    ? 'من ${_winner.totalTickets} مشاركة '
                        '(${_winner.participants} زبون)'
                    : 'ربح بـ ${_winner.tickets} مشاركات من '
                        '${_winner.totalTickets} (${_winner.participants} زبون)',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 6),
              Theme(
                data: Theme.of(context)
                    .copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('كل المشاركين',
                      style: TextStyle(fontSize: 13)),
                  children: [_RowsList(rows: _rows, highlight: _winner.name)],
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (!_done)
          TextButton(
            key: const Key('lottery-reveal'),
            onPressed: () => setState(_finish),
            child: const Text('إظهار الفائز الآن'),
          )
        else
          ElevatedButton(
            key: const Key('lottery-done'),
            onPressed: () => Navigator.pop(context),
            child: const Text('تم'),
          ),
      ],
    );
  }
}
