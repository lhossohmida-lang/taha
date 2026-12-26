import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/app_navigation_drawer.dart';
import '../../../sms/data/sms_events.dart';
import '../../data/lottery_repository.dart';
import '../../domain/lottery_math.dart';
import '../widgets/lottery_wheel.dart';

const _goldDark = Color(0xFFB8860B);

/// ما اختاره البائع قبل السحب.
class DrawRequest {
  final int count;
  final bool excludePrevious;
  const DrawRequest(this.count, this.excludePrevious);
}

/// قسم القرعة: زر تشغيل الوضع، الزبائن المسجّلون، والعجلة.
class LotteryScreen extends ConsumerStatefulWidget {
  /// مدة دوران العجلة لكل فائز.
  final Duration spinDuration;

  /// الاستراحة بين فائز وآخر حين يُسحب أكثر من واحد.
  final Duration pauseBetween;

  /// فُتحت من القائمة الجانبية (لا من زر نقطة البيع): تظهر فيها القائمة.
  final bool asSection;

  const LotteryScreen({
    super.key,
    this.asSection = false,
    this.spinDuration = const Duration(seconds: 7),
    this.pauseBetween = const Duration(milliseconds: 1200),
  });

  @override
  ConsumerState<LotteryScreen> createState() => _LotteryScreenState();
}

class _LotteryScreenState extends ConsumerState<LotteryScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: widget.spinDuration,
  );
  final _random = Random();

  double _rotation = 0;
  double _from = 0;
  double _to = 0;

  bool _drawing = false;
  bool _skip = false;

  /// أجزاء العجلة مجمّدة أثناء السحب (بيع جديد لا يغيّر العجلة وهي تدور).
  List<WheelSegment>? _frozen;

  /// فائزو السحبة الجارية، يظهرون واحداً بعد الآخر.
  List<LotteryWinner> _revealed = const [];

  @override
  void initState() {
    super.initState();
    _spin.addListener(() {
      final t = Curves.easeOutQuart.transform(_spin.value);
      setState(() => _rotation = _from + (_to - _from) * t);
    });
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  List<LotteryRow> _eligible(LotterySession s, bool excludePrevious) {
    final rows = groupTickets(s.entries);
    if (!excludePrevious) return rows;
    final won = {for (final n in s.previousWinners) nameKey(n)};
    return rows.where((r) => !won.contains(nameKey(r.name))).toList();
  }

  Future<void> _toggle(bool on) async {
    await ref.read(lotteryRepositoryProvider).setActive(on);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            on
                ? 'وضع القرعة مشغّل — سيُطلب اسم الزبون ورقمه مع كل بيع'
                : 'وضع القرعة متوقّف — البيع عادي، والمشاركون باقون',
          ),
          backgroundColor: on ? _goldDark : null,
        ),
      );
  }

  Future<void> _newLottery(LotterySession s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('قرعة جديدة؟'),
        content: Text(
          'سيُمسح ${groupTickets(s.entries).length} مشارك وكل السحبات السابقة. '
          'لا يمكن التراجع.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('رجوع'),
          ),
          ElevatedButton(
            key: const Key('lottery-confirm-reset'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('مسح وبدء قرعة جديدة'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(lotteryRepositoryProvider).reset();
    if (mounted) setState(() => _revealed = const []);
  }

  Future<void> _draw(LotterySession session) async {
    final hasPrevious = session.previousWinners.isNotEmpty;
    final request = await showDialog<DrawRequest>(
      context: context,
      builder: (_) => _DrawDialog(
        eligible: (exclude) => _eligible(session, exclude).length,
        hasPrevious: hasPrevious,
      ),
    );
    if (request == null || !mounted) return;

    final rows = _eligible(session, request.excludePrevious);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _drawing = true;
      _skip = false;
      _revealed = const [];
      _frozen = wheelSegments(rows);
    });

    LotteryDraw draw;
    try {
      draw = await ref
          .read(lotteryRepositoryProvider)
          .drawWinners(request.count, excludePrevious: request.excludePrevious);
    } catch (e) {
      debugPrint('lottery draw failed: $e');
      if (mounted) {
        setState(() {
          _drawing = false;
          _frozen = null;
        });
      }
      messenger.showSnackBar(
        const SnackBar(
          content: Text('تعذّر السحب — يحتاج اتصالاً بالإنترنت. لم يُسحب أحد.'),
          backgroundColor: Colors.red,
          duration: Duration(seconds: 6),
        ),
      );
      return;
    }

    if (draw.winners.isEmpty) {
      if (mounted) {
        setState(() {
          _drawing = false;
          _frozen = null;
        });
      }
      messenger.showSnackBar(
        const SnackBar(content: Text('لا يوجد مشاركون للسحب')),
      );
      return;
    }

    // الرسائل للفائزين (إن كان نظام الرسائل مشغّلاً). لا تنتظر العجلة.
    unawaited(
      ref.read(smsEventsProvider).lotteryWinners(draw.id, draw.winners),
    );

    final segments = _frozen!;
    for (var i = 0; i < draw.winners.length; i++) {
      if (!mounted) return;
      final w = draw.winners[i];
      final target = wheelTarget(segments, w.name, _rotation, _random);
      if (_skip) {
        setState(() => _rotation = target);
      } else {
        _from = _rotation;
        _to = target;
        await _spin.forward(from: 0).orCancel.catchError((_) {});
        if (!mounted) return;
        if (_skip) setState(() => _rotation = target);
      }
      setState(() => _revealed = [..._revealed, w]);
      if (i < draw.winners.length - 1 && !_skip) {
        await Future<void>.delayed(widget.pauseBetween);
      }
    }
    if (mounted) {
      setState(() {
        _drawing = false;
        _frozen = null;
      });
    }
  }

  void _skipAnimation() {
    _skip = true;
    if (_spin.isAnimating) {
      _spin.stop();
      setState(() => _rotation = _to);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(lotteryProvider).value ?? LotterySession.idle;
    final rows = groupTickets(session.entries);
    final winners = _drawing
        ? _revealed
        : (_revealed.isNotEmpty
              ? _revealed
              : (session.lastDraw?.winners ?? const <LotteryWinner>[]));

    return Scaffold(
      drawer: widget.asSection ? const AppNavigationDrawer() : null,
      appBar: AppBar(
        title: const Text('طومبولة'),
        actions: [
          const Center(
            child: Text('وضع القرعة', style: TextStyle(fontSize: 13)),
          ),
          Switch(
            key: const Key('lottery-switch'),
            value: session.active,
            activeThumbColor: _goldDark,
            onChanged: _drawing ? null : _toggle,
          ),
          PopupMenuButton<String>(
            key: const Key('lottery-menu'),
            enabled: !_drawing,
            onSelected: (v) {
              if (v == 'reset') _newLottery(session);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'reset',
                child: Text('قرعة جديدة (مسح المشاركين)'),
              ),
            ],
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth >= 760;
          final participants = _ParticipantsPanel(
            rows: rows,
            winners: {for (final n in session.previousWinners) nameKey(n)},
            active: session.active,
          );
          final wheel = _wheelPanel(session, rows, winners, wide);
          if (wide) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: min(360, c.maxWidth * 0.36),
                    child: participants,
                  ),
                  const SizedBox(width: 16),
                  Expanded(child: wheel),
                ],
              ),
            );
          }
          return Column(
            children: [
              SizedBox(
                height: min(240, c.maxHeight * 0.34),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                  child: participants,
                ),
              ),
              Expanded(child: wheel),
            ],
          );
        },
      ),
    );
  }

  Widget _wheelPanel(
    LotterySession session,
    List<LotteryRow> rows,
    List<LotteryWinner> winners,
    bool wide,
  ) {
    final segments = _frozen ?? wheelSegments(rows);
    final canDraw = !_drawing && rows.isNotEmpty;
    return LayoutBuilder(
      builder: (context, c) {
        final size = min(
          c.maxWidth - 24,
          wide ? min(c.maxHeight - 190, 460) : 340,
        ).clamp(160, 460).toDouble();
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            children: [
              SizedBox(
                width: size,
                child: LotteryWheel(segments: segments, rotation: _rotation),
              ),
              const SizedBox(height: 12),
              if (_drawing)
                TextButton.icon(
                  key: const Key('lottery-skip-spin'),
                  onPressed: _skipAnimation,
                  icon: const Icon(Icons.fast_forward),
                  label: const Text('إظهار النتيجة الآن'),
                )
              else
                ElevatedButton.icon(
                  key: const Key('lottery-draw'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _goldDark,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 36,
                      vertical: 14,
                    ),
                    textStyle: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  onPressed: canDraw ? () => _draw(session) : null,
                  icon: const Icon(Icons.casino_outlined),
                  label: const Text('سحب'),
                ),
              const SizedBox(height: 14),
              if (winners.isNotEmpty) ...[
                Text(
                  winners.length == 1 ? 'الفائز' : 'الفائزون',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: _goldDark,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (var i = 0; i < winners.length; i++)
                      WinnerFlipCard(
                        key: ValueKey('winner-${winners[i].name}-$i'),
                        winner: winners[i],
                        index: i,
                      ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _ParticipantsPanel extends StatelessWidget {
  final List<LotteryRow> rows;
  final Set<String> winners;
  final bool active;

  const _ParticipantsPanel({
    required this.rows,
    required this.winners,
    required this.active,
  });

  @override
  Widget build(BuildContext context) {
    final tickets = rows.fold<int>(0, (s, r) => s + r.tickets);
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Row(
              children: [
                const Icon(Icons.people_outline, color: _goldDark),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'الزبائن المسجّلون (${rows.length})',
                    key: const Key('lottery-participants-title'),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                Text(
                  '$tickets مشاركة',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: rows.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        active
                            ? 'لا مشاركين بعد. كل بيع باسم الزبون ورقمه يُسجَّل هنا.'
                            : 'لا مشاركين. شغّل وضع القرعة فيُطلب اسم الزبون ورقمه مع كل بيع.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.grey),
                      ),
                    ),
                  )
                : ListView.separated(
                    key: const Key('lottery-participants'),
                    itemCount: rows.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final r = rows[i];
                      final won = winners.contains(nameKey(r.name));
                      return ListTile(
                        dense: true,
                        leading: Icon(
                          won ? Icons.emoji_events : Icons.person_outline,
                          color: won ? _goldDark : Colors.grey,
                        ),
                        title: Text(
                          r.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: won
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Tooltip(
                              message: r.hasPhone ? 'رقمه مسجّل' : 'بلا رقم',
                              child: Icon(
                                r.hasPhone ? Icons.phone : Icons.phone_disabled,
                                size: 16,
                                color: r.hasPhone ? Colors.green : Colors.grey,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              r.tickets == 1
                                  ? 'مشاركة'
                                  : '${r.tickets} مشاركات',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.grey,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// يسأل عن عدد الفائزين قبل السحب.
class _DrawDialog extends StatefulWidget {
  final int Function(bool excludePrevious) eligible;
  final bool hasPrevious;
  const _DrawDialog({required this.eligible, required this.hasPrevious});

  @override
  State<_DrawDialog> createState() => _DrawDialogState();
}

class _DrawDialogState extends State<_DrawDialog> {
  int _count = 1;
  bool _exclude = true;

  int get _max => min(20, widget.eligible(_exclude));

  @override
  Widget build(BuildContext context) {
    final max = _max;
    if (_count > max && max > 0) _count = max;
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text(
        'كم فائز؟',
        style: TextStyle(fontWeight: FontWeight.bold),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton.filledTonal(
                key: const Key('lottery-count-minus'),
                onPressed: _count > 1 ? () => setState(() => _count--) : null,
                icon: const Icon(Icons.remove),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Text(
                  '$_count',
                  key: const Key('lottery-count-value'),
                  style: const TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton.filledTonal(
                key: const Key('lottery-count-plus'),
                onPressed: _count < max ? () => setState(() => _count++) : null,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            max == 0
                ? 'لا يوجد مشاركون يمكن سحبهم'
                : 'من بين $max زبون يمكن أن يفوز',
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
          if (widget.hasPrevious)
            CheckboxListTile(
              key: const Key('lottery-exclude'),
              contentPadding: EdgeInsets.zero,
              value: _exclude,
              onChanged: (v) => setState(() => _exclude = v ?? true),
              title: const Text(
                'استبعاد من فاز من قبل في هذه القرعة',
                style: TextStyle(fontSize: 13),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('رجوع'),
        ),
        ElevatedButton(
          key: const Key('lottery-start-draw'),
          onPressed: max == 0
              ? null
              : () => Navigator.pop(context, DrawRequest(_count, _exclude)),
          child: const Text('ابدأ السحب'),
        ),
      ],
    );
  }
}
