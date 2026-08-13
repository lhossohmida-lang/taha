import 'dart:math' as math;

import 'package:flutter/material.dart';

/// بيانات بطاقة إحصائية واحدة.
class StatCardData {
  final String title;
  final double value;
  final IconData icon;
  final Color color;
  final String? subtitle;

  const StatCardData({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
    this.subtitle,
  });

  String get formatted => '${value.toStringAsFixed(2)} د.ج';
}

/// ست بطاقات حول بطاقة دائرية في المنتصف.
///
/// التوزيع المطلوب: ثلاث يميناً وثلاث يساراً ورأس المال في دائرة فوقهم وسطاً.
/// على الشاشات الضيّقة تتحوّل إلى عمود واحد لأن الدائرة الوسطى تحتاج عرضاً.
class StatCardsGrid extends StatelessWidget {
  final List<StatCardData> right;
  final List<StatCardData> left;
  final StatCardData center;

  /// الوجه الخلفي للدائرة (الزكاة) — يظهر بالضغط على الدائرة.
  final StatCardData? centerBack;

  /// سطر توضيحي يظهر أسفل الوجه الخلفي.
  final String? centerBackHint;

  const StatCardsGrid({
    super.key,
    required this.right,
    required this.left,
    required this.center,
    this.centerBack,
    this.centerBackHint,
  });

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 760;

    if (!isWide) {
      return Column(
        children: [
          _CenterCircle(front: center, back: centerBack, backHint: centerBackHint),
          const SizedBox(height: 14),
          for (final d in [...right, ...left])
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _StatCard(data: d),
            ),
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // اليمين
        Expanded(
          child: Column(
            children: [
              for (final d in right)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _StatCard(data: d),
                ),
            ],
          ),
        ),
        const SizedBox(width: 14),
        // الدائرة في المنتصف وفوقهم — بوجهين: رأس المال والزكاة
        _CenterCircle(front: center, back: centerBack, backHint: centerBackHint),
        const SizedBox(width: 14),
        // اليسار
        Expanded(
          child: Column(
            children: [
              for (final d in left)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _StatCard(data: d),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// بطاقة تتفاعل مع المؤشّر: ظلّ تحتها، ويتلوّن الشريط الملامس فقط.
class _StatCard extends StatefulWidget {
  final StatCardData data;

  const _StatCard({required this.data});

  @override
  State<_StatCard> createState() => _StatCardState();
}

class _StatCardState extends State<_StatCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final d = widget.data;

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(0, _hover ? -2 : 0, 0),
        height: 86,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: d.color.withOpacity(_hover ? 0.45 : 0.18)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(_hover ? 0.14 : 0.05),
              blurRadius: _hover ? 16 : 6,
              offset: Offset(0, _hover ? 7 : 2),
            ),
          ],
        ),
        child: Row(
          children: [
            // الشريط الجانبي وحده هو ما يتلوّن عند المرور
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: _hover ? 7 : 4,
              decoration: BoxDecoration(
                color: d.color.withOpacity(_hover ? 1 : 0.55),
                borderRadius: const BorderRadiusDirectional.horizontal(
                  start: Radius.circular(13),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Icon(d.icon, color: d.color, size: 22),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(left: 10),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      d.title,
                      style: const TextStyle(
                          fontSize: 12, color: Color(0xFF7A6B76), fontWeight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    // FittedBox يمنع أي رقم كبير من الخروج عن البطاقة
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        d.formatted,
                        style: TextStyle(
                            fontSize: 19, fontWeight: FontWeight.bold, color: d.color),
                        maxLines: 1,
                      ),
                    ),
                    if (d.subtitle != null)
                      Text(
                        d.subtitle!,
                        style: const TextStyle(fontSize: 10, color: Color(0xFF9C8F98)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// الدائرة الوسطى. تدعم وجهاً خلفياً اختيارياً يظهر بالضغط.
class _CenterCircle extends StatefulWidget {
  final StatCardData front;
  final StatCardData? back;
  final String? backHint;

  const _CenterCircle({required this.front, this.back, this.backHint});

  @override
  State<_CenterCircle> createState() => _CenterCircleState();
}

class _CenterCircleState extends State<_CenterCircle>
    with SingleTickerProviderStateMixin {
  bool _hover = false;
  bool _showBack = false;
  late final AnimationController _flip = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 480),
  );

  @override
  void dispose() {
    _flip.dispose();
    super.dispose();
  }

  void _toggle() {
    if (widget.back == null) return;
    setState(() => _showBack = !_showBack);
    if (_showBack) {
      _flip.forward();
    } else {
      _flip.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: widget.back == null ? MouseCursor.defer : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: _toggle,
        child: AnimatedBuilder(
          animation: _flip,
          builder: (context, _) {
            final angle = _flip.value * math.pi;
            // بعد نصف الدوران نعرض الوجه الخلفي معكوساً ليُقرأ صحيحاً.
            final isBackVisible = angle > math.pi / 2;
            final data = isBackVisible ? (widget.back ?? widget.front) : widget.front;

            return Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0012)
                ..rotateY(angle),
              child: Transform(
                alignment: Alignment.center,
                transform: isBackVisible
                    ? (Matrix4.identity()..rotateY(math.pi))
                    : Matrix4.identity(),
                child: _face(data, isBackVisible),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _face(StatCardData d, bool isBack) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      transform: Matrix4.translationValues(0, _hover ? -3 : 0, 0),
      width: 168,
      height: 168,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [d.color.withOpacity(0.92), d.color],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        boxShadow: [
          BoxShadow(
            color: d.color.withOpacity(_hover ? 0.42 : 0.22),
            blurRadius: _hover ? 26 : 14,
            offset: Offset(0, _hover ? 10 : 5),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(d.icon, color: Colors.white, size: 24),
          const SizedBox(height: 5),
          Text(d.title,
              style: const TextStyle(
                  color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                d.value.toStringAsFixed(0),
                style: const TextStyle(
                    color: Colors.white, fontSize: 25, fontWeight: FontWeight.bold),
                maxLines: 1,
              ),
            ),
          ),
          const Text('د.ج', style: TextStyle(color: Colors.white70, fontSize: 11)),
          if (isBack && widget.backHint != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(widget.backHint!,
                  style: const TextStyle(color: Colors.white70, fontSize: 9),
                  textAlign: TextAlign.center,
                  maxLines: 2),
            ),
          if (widget.back != null) ...[
            const SizedBox(height: 3),
            const Icon(Icons.flip_camera_android, color: Colors.white54, size: 13),
          ],
        ],
      ),
    );
  }
}
