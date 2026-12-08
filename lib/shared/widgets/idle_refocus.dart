import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// يعيد المؤشر إلى [focusNode] بعد [delay] من السكون.
///
/// قارئ الباركود يكتب حيث المؤشر؛ فإن ضغط البائع زراً أو منتجاً ثم مسح،
/// وجب أن يكون المؤشر قد عاد إلى خانة البحث وحده.
///
/// لا يخطفه من نافذة مفتوحة، ولا من القائمة الجانبية، ولا من خانة أخرى
/// يكتب فيها.
class IdleRefocus extends StatefulWidget {
  const IdleRefocus({
    super.key,
    required this.focusNode,
    required this.child,
    this.canRefocus,
    this.delay = const Duration(seconds: 1),
  });

  final FocusNode focusNode;
  final bool Function()? canRefocus;
  final Duration delay;
  final Widget child;

  @override
  State<IdleRefocus> createState() => _IdleRefocusState();
}

class _IdleRefocusState extends State<IdleRefocus> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    HardwareKeyboard.instance.addHandler(_onKey);
    // المؤشر قد يضيع دون لمس: نافذة تُغلق وحدها بعد الطباعة.
    FocusManager.instance.addListener(_arm);
    _arm();
  }

  @override
  void dispose() {
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    HardwareKeyboard.instance.removeHandler(_onKey);
    FocusManager.instance.removeListener(_arm);
    _timer?.cancel();
    super.dispose();
  }

  void _onPointer(PointerEvent event) {
    // مجرّد تحريك الفأرة لا يُحسب نشاطاً.
    if (event is PointerHoverEvent) return;
    _arm();
  }

  bool _onKey(KeyEvent event) {
    _arm();
    return false;
  }

  void _arm() {
    _timer?.cancel();
    _timer = Timer(widget.delay, _refocus);
  }

  void _refocus() {
    if (!mounted || widget.focusNode.hasPrimaryFocus) return;
    if (!(widget.canRefocus?.call() ?? true)) return;
    final route = ModalRoute.of(context);
    if (route != null && (!route.isCurrent || route.willHandlePopInternally)) {
      // نافذة فوق الشاشة: نعود للمحاولة بعد إغلاقها.
      _arm();
      return;
    }
    final field = FocusManager.instance.primaryFocus?.context
        ?.findAncestorStateOfType<EditableTextState>();
    if (field != null && !field.widget.readOnly) return;
    widget.focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
