import 'dart:math';

import 'package:flutter/material.dart';

import '../../domain/lottery_math.dart';

const _palette = [
  Color(0xFFC6A449),
  Color(0xFFA2829F),
  Color(0xFF8E6B7C),
  Color(0xFFD9B97A),
  Color(0xFF6F5566),
  Color(0xFFB99AB4),
];

/// عجلة القرعة: كل مشارك جزء بقدر مشاركاته، والمؤشّر ثابت في الأعلى.
///
/// [rotation] بالدورات (1 = دورة كاملة مع عقارب الساعة).
class LotteryWheel extends StatelessWidget {
  final List<WheelSegment> segments;
  final double rotation;

  const LotteryWheel({
    super.key,
    required this.segments,
    required this.rotation,
  });

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.only(top: 14),
              child: CustomPaint(
                key: const Key('lottery-wheel'),
                painter: _WheelPainter(segments, rotation),
              ),
            ),
          ),
          // المؤشّر.
          const Positioned(
            top: 0,
            child: CustomPaint(size: Size(30, 30), painter: _PointerPainter()),
          ),
          // المحور.
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              border: Border.all(color: const Color(0xFFB8860B), width: 3),
              boxShadow: const [
                BoxShadow(color: Colors.black26, blurRadius: 6),
              ],
            ),
            child: const Icon(
              Icons.card_giftcard,
              color: Color(0xFFB8860B),
              size: 22,
            ),
          ),
        ],
      ),
    );
  }
}

class _WheelPainter extends CustomPainter {
  final List<WheelSegment> segments;
  final double rotation;
  _WheelPainter(this.segments, this.rotation);

  @override
  void paint(Canvas canvas, Size size) {
    final radius = min(size.width, size.height) / 2;
    final center = Offset(size.width / 2, size.height / 2);
    final rect = Rect.fromCircle(center: Offset.zero, radius: radius);

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(rotation * 2 * pi);

    if (segments.isEmpty) {
      canvas.drawCircle(
        Offset.zero,
        radius,
        Paint()..color = const Color(0xFFEDE4EA),
      );
    }

    final showLabels = segments.length <= 40;
    for (var i = 0; i < segments.length; i++) {
      final seg = segments[i];
      final start = -pi / 2 + seg.start * 2 * pi;
      final sweep = seg.sweep * 2 * pi;
      var color = _palette[i % _palette.length];
      // آخر جزء لا يلتصق بلون الأول.
      if (i == segments.length - 1 && i > 0 && i % _palette.length == 0) {
        color = _palette[1];
      }
      canvas.drawArc(rect, start, sweep, true, Paint()..color = color);
      canvas.drawArc(
        rect,
        start,
        sweep,
        true,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = Colors.white,
      );

      if (showLabels && sweep >= 7 * pi / 180) {
        final mid = start + sweep / 2;
        canvas.save();
        canvas.rotate(mid);
        final tp = TextPainter(
          text: TextSpan(
            text: seg.name,
            style: TextStyle(
              color: Colors.white,
              fontSize: (radius / 13).clamp(9, 16).toDouble(),
              fontWeight: FontWeight.bold,
              shadows: const [Shadow(color: Colors.black38, blurRadius: 2)],
            ),
          ),
          textDirection: TextDirection.rtl,
          maxLines: 1,
          ellipsis: '…',
        )..layout(maxWidth: radius * 0.62);
        tp.paint(canvas, Offset(radius * 0.92 - tp.width, -tp.height / 2));
        canvas.restore();
      }
    }

    canvas.drawCircle(
      Offset.zero,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..color = const Color(0xFFB8860B),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WheelPainter old) =>
      old.rotation != rotation || old.segments != segments;
}

class _PointerPainter extends CustomPainter {
  const _PointerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width / 2, size.height)
      ..lineTo(0, 0)
      ..lineTo(size.width, 0)
      ..close();
    canvas.drawShadow(path, Colors.black, 3, false);
    canvas.drawPath(path, Paint()..color = const Color(0xFFB71C1C));
  }

  @override
  bool shouldRepaint(_PointerPainter old) => false;
}

/// بطاقة فائز: الاسم على الوجه، والضغط يقلبها فيظهر رقم هاتفه.
class WinnerFlipCard extends StatefulWidget {
  final LotteryWinner winner;
  final int index;

  const WinnerFlipCard({super.key, required this.winner, required this.index});

  @override
  State<WinnerFlipCard> createState() => _WinnerFlipCardState();
}

class _WinnerFlipCardState extends State<WinnerFlipCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flip = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );

  @override
  void dispose() {
    _flip.dispose();
    super.dispose();
  }

  void _toggle() {
    if (_flip.isAnimating) return;
    _flip.value < 0.5 ? _flip.forward() : _flip.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.winner;
    return GestureDetector(
      key: Key('winner-card-${widget.index}'),
      onTap: _toggle,
      child: AnimatedBuilder(
        animation: _flip,
        builder: (context, _) {
          final angle = _flip.value * pi;
          final back = angle > pi / 2;
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0015)
              ..rotateY(angle),
            child: back
                ? Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()..rotateY(pi),
                    child: _face(
                      key: Key('winner-back-${widget.index}'),
                      color: const Color(0xFF6F5566),
                      icon: w.phone.isEmpty
                          ? Icons.phone_disabled
                          : Icons.phone_in_talk,
                      title: w.phone.isEmpty ? 'لم يُسجَّل رقم' : w.phone,
                      subtitle: w.name,
                      ltrTitle: w.phone.isNotEmpty,
                    ),
                  )
                : _face(
                    key: Key('winner-front-${widget.index}'),
                    color: const Color(0xFFB8860B),
                    icon: Icons.emoji_events,
                    title: w.name,
                    subtitle: 'اضغط لرؤية الرقم',
                  ),
          );
        },
      ),
    );
  }

  Widget _face({
    required Key key,
    required Color color,
    required IconData icon,
    required String title,
    required String subtitle,
    bool ltrTitle = false,
  }) {
    return Container(
      key: key,
      width: 170,
      height: 96,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6)],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: Colors.white, size: 22),
          const SizedBox(height: 4),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textDirection: ltrTitle ? TextDirection.ltr : null,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white70, fontSize: 11),
          ),
        ],
      ),
    );
  }
}
