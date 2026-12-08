import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'badge_scan.dart';

/// صفحة كاملة تريد أن يؤكّدها Enter. النوافذ المنبثقة لا تحتاجه.
class EnterConfirms extends StatelessWidget {
  const EnterConfirms({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Enter يضغط زر التأكيد في أي نافذة أو بطاقة منبثقة.
///
/// لا يمسّ الشاشات العادية (اختصارات نقطة البيع كما هي)، ولا يتدخّل إن كان
/// للعنصر المركَّز فعله الخاص بـ Enter: حقل له `onSubmitted`، حقل متعدّد
/// الأسطر، أو زر وصل إليه المستخدم بمفتاح Tab.
class EnterConfirmListener {
  final ScanBuffer _buffer = ScanBuffer();
  Element? _lastPressed;
  DateTime _lastAt = DateTime(0);

  void attach() => FocusManager.instance.addEarlyKeyEventHandler(_onKey);

  void detach() => FocusManager.instance.removeEarlyKeyEventHandler(_onKey);

  KeyEventResult _onKey(KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.enter &&
        key != LogicalKeyboardKey.numpadEnter) {
      final ch = event.character;
      if (ch != null && ch.length == 1) _buffer.add(ch, DateTime.now());
      return KeyEventResult.ignored;
    }
    // قارئ الباركود يختم بـ Enter: مسحٌ لا يؤكّد حذفاً ولا بيعاً.
    final scanned = _buffer.take(DateTime.now());
    if (scanned != null && scanned.length >= 4) return KeyEventResult.ignored;
    return _confirm() ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  bool _confirm() {
    final context = FocusManager.instance.primaryFocus?.context;
    if (context == null || !context.mounted) return false;

    final field = context.findAncestorStateOfType<EditableTextState>();
    if (field != null) {
      if (field.widget.maxLines != 1 || field.widget.onSubmitted != null) {
        return false;
      }
    } else if (Actions.maybeFind<ActivateIntent>(context) != null) {
      return false;
    }

    final route = ModalRoute.of(context);
    final Element? root = route is PopupRoute
        ? route.subtreeContext as Element?
        : _enclosingPage(context);
    if (root == null) return false;

    final button = _confirmButton(
      root,
      textFallback: route is PopupRoute && route is! ModalBottomSheetRoute,
    );
    if (button == null) return false;
    final onPressed = (button.widget as ButtonStyleButton).onPressed;
    if (onPressed == null) return false;

    // ضغطتان متتاليتان لا تسجّلان الدفعة مرّتين.
    final now = DateTime.now();
    if (identical(button, _lastPressed) &&
        now.difference(_lastAt) < const Duration(seconds: 1)) {
      return true;
    }
    _lastPressed = button;
    _lastAt = now;
    onPressed();
    return true;
  }

  static Element? _enclosingPage(BuildContext context) {
    Element? found;
    context.visitAncestorElements((e) {
      if (e.widget is! EnterConfirms) return true;
      found = e;
      return false;
    });
    return found;
  }

  /// آخر زر ممتلئ، وإلّا آخر زر نصّي بين أزرار النافذة («حذف»، «حسناً»).
  static Element? _confirmButton(Element root, {required bool textFallback}) {
    // أزرار AlertDialog داخل OverflowBar: هناك أولاً، لا في محتوى النافذة.
    final bar = _last(root, (w) => w is OverflowBar);
    final scope = bar ?? root;
    final primary =
        _last(scope, (w) => w is FilledButton || w is ElevatedButton);
    if (primary != null || bar == null || !textFallback) return primary;
    return _last(bar, (w) => w is TextButton);
  }

  static Element? _last(Element root, bool Function(Widget) test) {
    Element? found;
    void visit(Element e) {
      if (test(e.widget)) found = e;
      e.visitChildren(visit);
    }

    root.visitChildren(visit);
    return found;
  }
}
