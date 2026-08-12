import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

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
          final ok = await Printing.directPrintPdf(
            printer: printer,
            onLayout: (_) async => bytes,
            name: name,
            format: format,
            // لا نعيد تخطيط الصفحة: المقاس محسوب مسبقاً بدقّة.
            dynamicLayout: false,
            // القلب: نفرض المقاس على الدرايفر بدل أن نتبعه.
            usePrinterSettings: false,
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
