import 'package:flutter/services.dart';
import 'package:pdf/widgets.dart' as pw;

/// خط طباعة مضمّن في التطبيق (يعمل بلا إنترنت).
///
/// محرّك PDF يرسم العربية بأشكال الحروف الجاهزة (Presentation Forms)، فلا
/// يصلح إلا خط فيه هذه الأشكال. تجوال والمراعي ولاله‌زار فُحصت لذلك؛ أمّا
/// الرقعة وشهرزاد فتخرج حروفهما مقطّعة فلم تُضمَّن.
class PrintFont {
  final String id;
  final String label;
  final String regular;
  final String bold;

  const PrintFont(this.id, this.label, this.regular, [String? bold])
      : bold = bold ?? regular;

  static const amiri = PrintFont('amiri', 'أميري — كلاسيكي',
      'assets/fonts/Amiri-Regular.ttf', 'assets/fonts/Amiri-Bold.ttf');
  static const tajawal = PrintFont('tajawal', 'تجوال — عصري',
      'assets/fonts/Tajawal-Regular.ttf', 'assets/fonts/Tajawal-Bold.ttf');
  static const almarai = PrintFont('almarai', 'المراعي — واضح',
      'assets/fonts/Almarai-Regular.ttf', 'assets/fonts/Almarai-Bold.ttf');
  static const lalezar = PrintFont(
      'lalezar', 'لاله‌زار — عريض للعناوين', 'assets/fonts/Lalezar-Regular.ttf');

  static const all = [amiri, tajawal, almarai, lalezar];

  /// اسم الخط في Flutter (مسجّل في pubspec) لمعاينة المصمّم.
  String get family => switch (id) {
        'tajawal' => 'Tajawal',
        'almarai' => 'Almarai',
        'lalezar' => 'Lalezar',
        _ => 'Amiri',
      };

  /// الخط بمعرّفه، وأميري إن كان مجهولاً.
  static PrintFont of(String? id) =>
      all.where((f) => f.id == id).firstOrNull ?? amiri;
}

/// الخطّان (عادي وعريض) جاهزين لمحرّك PDF.
class PdfFontPair {
  final pw.Font regular;
  final pw.Font bold;

  const PdfFontPair(this.regular, this.bold);
}

/// خطوط عربية مضمّنة داخل التطبيق (بدون إنترنت) حتى تظهر الحروف العربية
/// بشكل صحيح في الفواتير والتيكات المطبوعة.
class PdfFonts {
  static final Map<String, PdfFontPair> _loaded = {};

  static Future<PdfFontPair> load(PrintFont font) async {
    final cached = _loaded[font.id];
    if (cached != null) return cached;
    final regular = pw.Font.ttf(await rootBundle.load(font.regular));
    final bold = font.bold == font.regular
        ? regular
        : pw.Font.ttf(await rootBundle.load(font.bold));
    return _loaded[font.id] = PdfFontPair(regular, bold);
  }

  static Future<void> ensureLoaded() => load(PrintFont.amiri);

  static pw.Font get regular => _loaded['amiri']!.regular;
  static pw.Font get bold => _loaded['amiri']!.bold;

  /// ثيم جاهز للاستعمال مع pw.Page(theme: ...)
  ///
  /// ما لا يوجد في الخط المختار (تشكيل نادر مثلاً) يُرسم بأميري.
  static Future<pw.ThemeData> theme([PrintFont font = PrintFont.amiri]) async {
    final amiri = await load(PrintFont.amiri);
    final pair = await load(font);
    return pw.ThemeData.withFont(
      base: pair.regular,
      bold: pair.bold,
      italic: pair.regular,
      boldItalic: pair.bold,
      fontFallback: font.id == 'amiri' ? const [] : [amiri.regular],
    );
  }

  /// كل الخطوط التي يحتاجها تصميم، محمّلة مسبقاً لرسمه.
  static Future<Map<String, PdfFontPair>> forIds(Iterable<String> ids) async {
    final out = <String, PdfFontPair>{};
    for (final id in {...ids, 'amiri'}) {
      final font = PrintFont.of(id);
      out[font.id] = await load(font);
    }
    return out;
  }
}
