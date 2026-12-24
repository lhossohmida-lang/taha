import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../features/auth/domain/models/user_model.dart';
import '../../features/employees/data/attendance_repository.dart';
import '../../features/employees/domain/attendance.dart';
import '../utils/barcode_matcher.dart';
import 'scan_digits.dart';

/// رسائل تظهر من أي شاشة.
final GlobalKey<ScaffoldMessengerState> appMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

/// يجمع ما يكتبه قارئ الباركود.
///
/// القارئ السلكي لوحة مفاتيح سريعة جداً تنتهي بـ Enter. فاصل أطول من
/// [maxGap] يعني أن إنساناً يكتب، فنبدأ من جديد.
class ScanBuffer {
  static const maxGap = Duration(milliseconds: 120);

  final StringBuffer _chars = StringBuffer();
  DateTime? _last;

  void add(String ch, DateTime at) {
    if (_last != null && at.difference(_last!) > maxGap) _chars.clear();
    _chars.write(ch);
    _last = at;
  }

  /// ما قُرئ حتى لحظة Enter، أو null إن لم يكن من قارئ.
  String? take(DateTime at) {
    final fresh = _last != null && at.difference(_last!) <= maxGap;
    final value = _chars.toString();
    _chars.clear();
    _last = null;
    return fresh && value.isNotEmpty ? value : null;
  }
}

UserModel? employeeForBadge(List<UserModel> employees, String raw) {
  final code = BarcodeMatcher.normalize(raw);
  if (code.isEmpty) return null;
  for (final e in employees) {
    if (e.badgeCode.isNotEmpty && e.badgeCode == code) return e;
  }
  return null;
}

/// يسجّل الدخول أو الخروج ويعرض رسالة.
Future<void> recordBadge(String storeId, UserModel employee) async {
  final now = DateTime.now();
  final outcome = await recordScan(storeId, employee.uid, now);
  final time =
      '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

  final (text, color) = switch (outcome.kind) {
    ScanKind.checkIn => ('${employee.name} — دخول $time', Colors.green),
    ScanKind.checkOut => ('${employee.name} — خروج $time', Colors.blueGrey),
    ScanKind.duplicate => ('${employee.name} — مسجّل للتوّ', Colors.orange),
  };
  SystemSound.play(SystemSoundType.click);
  appMessengerKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(text,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
      backgroundColor: color,
      duration: const Duration(seconds: 4),
    ));
}

/// يلتقط بطاقات العمال من **أي شاشة** ما دام التطبيق مفتوحاً.
///
/// يعمل قبل أي عنصر آخر ([FocusManager.addEarlyKeyEventHandler]) ويستهلك
/// Enter البطاقة، وإلّا وصل إلى نقطة البيع فأكّد السلّة بيعاً.
class BadgeScanListener {
  BadgeScanListener({
    required this.employees,
    required this.storeId,
    this.onBadge = recordBadge,
    this.onOtherScan,
  });

  /// مسحٌ ليس لبطاقة (باركود وصل). يرجع true إن تكفّل به.
  final bool Function(String raw)? onOtherScan;

  final Future<void> Function(String storeId, UserModel employee) onBadge;

  final List<UserModel> Function() employees;
  final String? Function() storeId;

  final ScanBuffer _buffer = ScanBuffer();

  void attach() => FocusManager.instance.addEarlyKeyEventHandler(_onKey);

  void detach() => FocusManager.instance.removeEarlyKeyEventHandler(_onKey);

  KeyEventResult _onKey(KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final now = DateTime.now();
    final key = event.logicalKey;

    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.tab) {
      final raw = _buffer.take(now);
      if (raw == null) return KeyEventResult.ignored;
      final employee = employeeForBadge(employees(), raw);
      final store = storeId();
      if (employee != null && store != null && store.isNotEmpty) {
        _eraseFromFocusedField(raw);
        onBadge(store, employee);
        return KeyEventResult.handled;
      }
      if (employee == null && (onOtherScan?.call(raw) ?? false)) {
        _eraseFromFocusedField(raw);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    // رقم المفتاح لا رمزه: القارئ يكتب & أو @ حسب لغة اللوحة.
    final ch = event.character;
    if (ch != null && ch.length == 1) {
      _buffer.add(physicalDigit(event) ?? ch, now);
    }
    return KeyEventResult.ignored;
  }

  /// أرقام البطاقة كُتبت في الحقل المركَّز قبل أن نعرف أنها بطاقة.
  void _eraseFromFocusedField(String raw) {
    final context = FocusManager.instance.primaryFocus?.context;
    final field = context?.findAncestorStateOfType<EditableTextState>();
    if (field == null) return;
    final text = field.textEditingValue.text;
    // بعض الحقول تحوّل رموز اللوحة الفرنسية إلى أرقام أثناء الكتابة.
    final tail = text.endsWith(raw) ? raw : BarcodeMatcher.normalize(raw);
    if (!text.endsWith(tail)) return;
    final kept = text.substring(0, text.length - tail.length);
    field.userUpdateTextEditingValue(
      TextEditingValue(
        text: kept,
        selection: TextSelection.collapsed(offset: kept.length),
      ),
      SelectionChangedCause.keyboard,
    );
  }
}
