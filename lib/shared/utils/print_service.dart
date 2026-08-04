import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

/// خدمة الطباعة التلقائية.
///
/// تحاول الطباعة مباشرة على الطابعة الافتراضية للنظام دون إظهار أي نافذة
/// تأكيد. إذا كانت المنصّة لا تدعم الطباعة المباشرة (مثل أندرويد) أو لم يتم
/// العثور على أي طابعة، يتم الرجوع إلى نافذة الطباعة العادية حتى لا تضيع
/// عملية الطباعة.
class PrintService {
  static Printer? _cachedPrinter;
  static PrintingInfo? _cachedInfo;

  /// إعادة ضبط الطابعة المحفوظة (تُستعمل إذا غيّر المستخدم الطابعة).
  static void resetPrinterCache() {
    _cachedPrinter = null;
  }

  static Future<PrintingInfo> _info() async {
    return _cachedInfo ??= await Printing.info();
  }

  static Future<Printer?> _resolvePrinter() async {
    if (_cachedPrinter != null) return _cachedPrinter;

    final info = await _info();
    if (!info.canListPrinters) return null;

    final printers = await Printing.listPrinters();
    if (printers.isEmpty) return null;

    Printer? chosen;
    for (final p in printers) {
      if (p.isDefault) {
        chosen = p;
        break;
      }
    }
    chosen ??= printers.firstWhere(
      (p) => p.isAvailable,
      orElse: () => printers.first,
    );

    _cachedPrinter = chosen;
    return chosen;
  }

  /// يطبع مستند PDF.
  ///
  /// يرجع `true` إذا تمت الطباعة مباشرة دون أي نافذة تأكيد،
  /// و`false` إذا اضطرّ التطبيق لفتح نافذة الطباعة الخاصة بالنظام.
  static Future<bool> printPdf({
    required Uint8List bytes,
    required String name,
    PdfPageFormat format = PdfPageFormat.roll80,
  }) async {
    try {
      final info = await _info();
      if (info.directPrint) {
        final printer = await _resolvePrinter();
        if (printer != null) {
          final ok = await Printing.directPrintPdf(
            printer: printer,
            onLayout: (_) async => bytes,
            name: name,
            format: format,
            dynamicLayout: false,
            usePrinterSettings: true,
          );
          if (ok) return true;
          // الطابعة المحفوظة فشلت: امسحها حتى نعيد البحث في المرة القادمة.
          _cachedPrinter = null;
        }
      }
    } catch (e) {
      debugPrint('PrintService: direct print failed -> $e');
      _cachedPrinter = null;
    }

    // خطة بديلة: نافذة الطباعة العادية للنظام.
    await Printing.layoutPdf(
      onLayout: (_) async => bytes,
      name: name,
      format: format,
      dynamicLayout: false,
    );
    return false;
  }

  /// يحوّل أول صفحة من ملف PDF إلى صورة PNG لعرض معاينة للفاتورة المطبوعة.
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
