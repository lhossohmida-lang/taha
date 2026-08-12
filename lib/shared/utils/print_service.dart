import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import 'printer_diagnostics.dart';

/// خدمة الطباعة.
///
/// نقطة جوهرية: نمرّر `usePrinterSettings: false` عمداً.
///
/// عند `true` يستعمل الملحق إعدادات الدرايفر كما هي، فيطبع الوصل على مقاس
/// الورق المضبوط في ويندوز (غالباً A4) — وهذا سبب اقتطاع أسفل الوصل وهدر
/// الورق، وسبب خروج تيكت الباركود موزّعاً على ملصقين.
///
/// عند `false` يبني الملحق DEVMODE بنفسه:
///   dmPaperSize = 0 (مخصّص) + dmPaperWidth/dmPaperLength من المقاس الممرَّر.
/// أي أن التطبيق يتحكّم في الدرايفر مباشرة ولا نحتاج تغيير الورق يدوياً.
class PrintService {
  static PrintingInfo? _cachedInfo;
  static List<Printer>? _cachedPrinters;

  static Future<PrintingInfo> _info() async => _cachedInfo ??= await Printing.info();

  static void clearCache() {
    _cachedPrinters = null;
  }

  /// قائمة الطابعات المتاحة (تُخزَّن مؤقتاً لأن الاستعلام بطيء نسبياً).
  static Future<List<Printer>> listPrinters({bool refresh = false}) async {
    if (refresh) _cachedPrinters = null;
    if (_cachedPrinters != null) return _cachedPrinters!;
    try {
      final info = await _info();
      if (!info.canListPrinters) return _cachedPrinters = const [];
      return _cachedPrinters = await Printing.listPrinters();
    } catch (e) {
      debugPrint('PrintService: listPrinters failed -> $e');
      return _cachedPrinters = const [];
    }
  }

  /// يبحث عن طابعة بالاسم، وإلا يرجع الافتراضية.
  static Future<Printer?> resolvePrinter(String preferredName) async {
    final printers = await listPrinters();
    if (printers.isEmpty) return null;

    if (preferredName.trim().isNotEmpty) {
      for (final p in printers) {
        if (p.name == preferredName) return p;
      }
      for (final p in printers) {
        if (p.url == preferredName) return p;
      }
      debugPrint('PrintService: printer "$preferredName" not found, using default');
    }

    for (final p in printers) {
      if (p.isDefault) return p;
    }
    return printers.first;
  }

  /// يطبع PDF بمقاس ورق مفروض من التطبيق.
  ///
  /// [format] يجب أن يكون بأبعاد نهائية (لا `double.infinity`) وإلا لن يستطيع
  /// الدرايفر ضبط طول الورق — احسب الطول الفعلي قبل الاستدعاء.
  ///
  /// يرجع `true` إذا تمت الطباعة مباشرة بلا أي نافذة.
  static Future<bool> printPdf({
    required Uint8List bytes,
    required String name,
    required PdfPageFormat format,
    String printerName = '',
  }) async {
    assert(format.height.isFinite && format.width.isFinite,
        'مقاس الورق يجب أن يكون نهائياً قبل الإرسال إلى الطابعة');

    try {
      final info = await _info();
      if (info.directPrint) {
        final printer = await resolvePrinter(printerName);
        if (printer != null) {
          // نكتب المقاس في الدرايفر نفسه قبل الطباعة، ثم نطبع بإعداداته.
          //
          // لماذا لا نترك الملحق يفرض المقاس (usePrinterSettings: false)؟
          // لأنه يبني DEVMODE مصفّراً بلا بيانات الدرايفر الخاصة (مقاس
          // الملصق، نوع الفجوة، السرعة، القتامة). الطابعات البسيطة تتسامح،
          // أمّا درايفرات الملصقات مثل Xprinter فتتجاهله وتبقى على فورمها
          // الطويل — فتتقدّم البكرة عدّة ملصقات في كل طباعة.
          //
          // هنا نأخذ DEVMODE الحقيقي من الدرايفر عبر DocumentProperties،
          // نضع فيه المقاس، نتركه يصحّحه، ونحفظه كافتراضي لهذا المستخدم.
          // بعدها usePrinterSettings: true يجعل CreateDC يستعمله كما هو.
          final applied = _applyPaperToDriver(printer.name, format);

          final ok = await Printing.directPrintPdf(
            printer: printer,
            onLayout: (_) async => bytes,
            name: name,
            format: format,
            // لا نعيد تخطيط الصفحة: المقاس محسوب مسبقاً بدقّة.
            dynamicLayout: false,
            // بعد ضبط الدرايفر نتبعه؛ وإن فشل الضبط نعود لفرض المقاس.
            usePrinterSettings: applied,
          );
          if (ok) return true;
          // الطابعة موجودة لكن الطباعة المباشرة أرجعت false. لا نُعيد
          // الإرسال عبر نافذة الطباعة هنا: قد تكون الورقة خرجت فعلاً
          // فتُطبع نسخة ثانية ويُهدر ملصق. نكتفي بالإبلاغ.
          debugPrint('PrintService: direct print returned false for "${printer.name}"');
          clearCache();
          return false;
        }
      }
    } catch (e) {
      debugPrint('PrintService: direct print failed -> $e');
      clearCache();
    }

    await Printing.layoutPdf(
      onLayout: (_) async => bytes,
      name: name,
      format: format,
      dynamicLayout: false,
      usePrinterSettings: false,
    );
    return false;
  }

  /// يكتب مقاس هذه الصفحة في درايفر الطابعة، ويتحقّق أن الدرايفر قبله.
  ///
  /// يرجع `true` إن صار مقاس صفحة الجهاز مطابقاً للمطلوب — عندها نطبع
  /// بإعدادات الدرايفر. وإن رفض الدرايفر نرجع `false` فيفرض الملحق المقاس
  /// كما كان يفعل سابقاً (أفضل من لا شيء).
  static bool _applyPaperToDriver(String printer, PdfPageFormat format) {
    if (!PrinterDiagnostics.isSupported) return false;

    final widthMm = ptToMm(format.width);
    final heightMm = ptToMm(format.height);
    if (widthMm <= 0 || heightMm <= 0) return false;

    try {
      final error = PrinterDiagnostics.applyPaperSize(
        printer,
        widthMm: widthMm,
        heightMm: heightMm,
      );
      if (error != null) {
        debugPrint('PrintService: applyPaperSize failed -> $error');
        return false;
      }

      // لا نثق بالنجاح المُعلن: نقيس صفحة الجهاز فعلاً.
      final probe = PrinterDiagnostics.probe(
        printer,
        widthMm: widthMm,
        heightMm: heightMm,
      );
      final ok = probe.error == null &&
          (probe.defaultWidthMm - widthMm).abs() < 0.6 &&
          (probe.defaultHeightMm - heightMm).abs() < 0.6;

      if (!ok) {
        debugPrint('PrintService: driver kept '
            '${probe.defaultWidthMm}x${probe.defaultHeightMm}mm '
            'instead of ${widthMm}x${heightMm}mm');
      }
      return ok;
    } catch (e) {
      debugPrint('PrintService: applyPaperToDriver threw -> $e');
      return false;
    }
  }

  /// نقاط PDF إلى مليمترات (72 نقطة = بوصة).
  static double ptToMm(double pt) => pt * 25.4 / 72.0;

  /// يحوّل أول صفحة من PDF إلى صورة PNG (للمعاينة داخل التطبيق).
  static Future<Uint8List?> rasterizeFirstPage(
    Uint8List pdfBytes, {
    double dpi = 160,
  }) async {
    try {
      final info = await _info();
      if (!info.canRaster) return null;
      await for (final page in Printing.raster(pdfBytes, pages: [0], dpi: dpi)) {
        return await page.toPng();
      }
    } catch (e) {
      debugPrint('PrintService: raster failed -> $e');
    }
    return null;
  }
}
