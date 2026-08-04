import 'package:flutter/services.dart';
import 'package:pdf/widgets.dart' as pw;

/// خطوط عربية مضمّنة داخل التطبيق (بدون إنترنت) حتى تظهر الحروف العربية
/// بشكل صحيح في الفواتير والتيكات المطبوعة.
class PdfFonts {
  static pw.Font? _regular;
  static pw.Font? _bold;

  static Future<void> ensureLoaded() async {
    _regular ??= pw.Font.ttf(await rootBundle.load('assets/fonts/Amiri-Regular.ttf'));
    _bold ??= pw.Font.ttf(await rootBundle.load('assets/fonts/Amiri-Bold.ttf'));
  }

  static pw.Font get regular => _regular!;
  static pw.Font get bold => _bold!;

  /// ثيم جاهز للاستعمال مع pw.Page(theme: ...)
  static Future<pw.ThemeData> theme() async {
    await ensureLoaded();
    return pw.ThemeData.withFont(
      base: _regular!,
      bold: _bold!,
      italic: _regular!,
      boldItalic: _bold!,
    );
  }
}
