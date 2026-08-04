import 'dart:ui';
import 'package:flutter/material.dart';

class GlassContainer extends StatelessWidget {
  final Widget child;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final BorderRadiusGeometry? borderRadius;
  final Color? color;
  final Color? borderColor;

  const GlassContainer({
    super.key,
    required this.child,
    this.width,
    this.height,
    this.padding,
    this.margin,
    this.borderRadius,
    this.color,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final defaultRadius = borderRadius ?? BorderRadius.circular(16);
    return Container(
      width: width,
      height: height,
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: defaultRadius,
        boxShadow: const [
          BoxShadow(
            color: Color(0x190F285A), // rgba(15, 40, 90, 0.10)
            offset: Offset(0, 8),
            blurRadius: 30,
          ),
          BoxShadow(
            color: Color(0x0C0F285A), // rgba(15, 40, 90, 0.05)
            offset: Offset(0, 2),
            blurRadius: 8,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: defaultRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 8.0, sigmaY: 8.0),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: color ?? Theme.of(context).cardTheme.color ?? Colors.white.withOpacity(0.3),
              borderRadius: defaultRadius,
              border: Border.all(
                color: borderColor ?? Colors.white.withOpacity(0.65),
                width: 1,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
