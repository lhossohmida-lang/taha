import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

final _digits = <PhysicalKeyboardKey, String>{
  PhysicalKeyboardKey.digit0: '0',
  PhysicalKeyboardKey.digit1: '1',
  PhysicalKeyboardKey.digit2: '2',
  PhysicalKeyboardKey.digit3: '3',
  PhysicalKeyboardKey.digit4: '4',
  PhysicalKeyboardKey.digit5: '5',
  PhysicalKeyboardKey.digit6: '6',
  PhysicalKeyboardKey.digit7: '7',
  PhysicalKeyboardKey.digit8: '8',
  PhysicalKeyboardKey.digit9: '9',
  PhysicalKeyboardKey.numpad0: '0',
  PhysicalKeyboardKey.numpad1: '1',
  PhysicalKeyboardKey.numpad2: '2',
  PhysicalKeyboardKey.numpad3: '3',
  PhysicalKeyboardKey.numpad4: '4',
  PhysicalKeyboardKey.numpad5: '5',
  PhysicalKeyboardKey.numpad6: '6',
  PhysicalKeyboardKey.numpad7: '7',
  PhysicalKeyboardKey.numpad8: '8',
  PhysicalKeyboardKey.numpad9: '9',
};

/// الرقم الذي قصده القارئ: ما وصل إن كان رقماً، وإلّا الرقم المطبوع على
/// المفتاح نفسه مهما كانت لغة لوحة المفاتيح.
String? physicalDigit(KeyEvent event) {
  final ch = event.character;
  if (ch != null && ch.length == 1 && '0123456789'.contains(ch)) return ch;
  return _digits[event.physicalKey];
}

/// يجعل قارئ الباركود يكتب أرقاماً في **كل** خانات التطبيق.
///
/// القارئ السلكي لوحة مفاتيح: يضغط مفاتيح الأرقام، وويندوز يترجمها حسب
/// اللغة المختارة، فيصل `&é"'(` أو `!@#$%` بدل `12345`. الرموز وحدها لا
/// تكفي للترجمة («(» تعني 5 في لوحة و9 في أخرى)، أمّا المفتاح نفسه فلا
/// يتغيّر — فنأخذ الرقم منه ونصحّح ما كُتب في الخانة.
///
/// الكتابة اليدوية لا تُمسّ: لا يُصحَّح إلا تتابع سريع (أسرع من يد إنسان)
/// من [minLength] مفاتيح أرقام متتالية على الأقل.
class ScanDigitsListener {
  static const maxGap = Duration(milliseconds: 120);
  static const minLength = 4;

  final StringBuffer _run = StringBuffer();
  DateTime? _last;
  bool _onlyDigits = true;

  /// هل وصل رمز غير رقم؟ وإلّا فالخانة سليمة ولا شيء يُصحَّح.
  bool _garbled = false;

  EditableTextState? _field;
  String _before = '';
  String _after = '';
  Timer? _settle;

  void attach() => FocusManager.instance.addEarlyKeyEventHandler(_onKey);

  void detach() {
    FocusManager.instance.removeEarlyKeyEventHandler(_onKey);
    _reset();
  }

  void _reset() {
    _settle?.cancel();
    _run.clear();
    _last = null;
    _onlyDigits = true;
    _garbled = false;
    _field = null;
  }

  static EditableTextState? _focusedField() => FocusManager
      .instance.primaryFocus?.context
      ?.findAncestorStateOfType<EditableTextState>();

  KeyEventResult _onKey(KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.tab) {
      // قبل أن يصل Enter إلى الخانة فتبحث بالرموز.
      _fix();
      _reset();
      return KeyEventResult.ignored;
    }

    final ch = event.character;
    if (ch == null || ch.isEmpty) return KeyEventResult.ignored; // Shift

    final now = DateTime.now();
    final field = _focusedField();
    if (_last == null ||
        now.difference(_last!) > maxGap ||
        !identical(field, _field)) {
      _reset();
      _start(field);
    }
    _last = now;

    final digit = physicalDigit(event);
    if (digit == null) {
      _onlyDigits = false;
    } else {
      _run.write(digit);
      if (ch != digit) _garbled = true;
    }

    // قارئ لا يختم بـ Enter: نصحّح حين يسكت.
    _settle?.cancel();
    if (_garbled && _onlyDigits && _run.length >= minLength) {
      _settle = Timer(const Duration(milliseconds: 150), () {
        _fix();
        _reset();
      });
    }
    return KeyEventResult.ignored;
  }

  void _start(EditableTextState? field) {
    _field = field;
    if (field == null) return;
    final value = field.textEditingValue;
    final sel = value.selection;
    if (sel.isValid) {
      _before = sel.textBefore(value.text);
      _after = sel.textAfter(value.text);
    } else {
      _before = value.text;
      _after = '';
    }
  }

  void _fix() {
    final field = _field;
    if (field == null || !field.mounted || !_garbled || !_onlyDigits) return;
    if (_run.length < minLength || field.widget.obscureText) return;
    final digits = _run.toString();
    final text = field.textEditingValue.text;
    if (text.length < _before.length + _after.length ||
        !text.startsWith(_before) ||
        !text.endsWith(_after)) {
      return;
    }
    final fixed = '$_before$digits$_after';
    if (text == fixed) return;
    field.userUpdateTextEditingValue(
      TextEditingValue(
        text: fixed,
        selection: TextSelection.collapsed(
            offset: _before.length + digits.length),
      ),
      SelectionChangedCause.keyboard,
    );
  }
}
