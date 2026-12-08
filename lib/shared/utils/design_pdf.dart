import 'dart:typed_data';

import 'package:pdf/widgets.dart' as pw;

import '../../features/settings/domain/models/print_design.dart';
import 'pdf_fonts.dart';

/// محاذاة PDF: محور y فيها للأعلى (1 = أعلى)، عكس Flutter.
pw.Alignment designAlignmentPdf(DesignItem item) =>
    pw.Alignment(item.x * 2 - 1, 1 - item.y * 2);

pw.TextAlign _textAlign(DesignAlign a) => switch (a) {
      DesignAlign.left => pw.TextAlign.left,
      DesignAlign.center => pw.TextAlign.center,
      DesignAlign.right => pw.TextAlign.right,
    };

/// يرسم مساحة حرّة من التصميم بمقاسها بالنقاط (pt).
///
/// [barcode] يرسم الباركود بالارتفاع المطلوب (للتيكت فقط).
/// [fonts] من [PdfFonts.forIds]، و[font] خط التصميم لما لم يُحدَّد خطه.
pw.Widget designZonePdf({
  required double width,
  required double height,
  required List<DesignItem> items,
  required Map<String, String> values,
  required Map<String, PdfFontPair> fonts,
  String font = 'amiri',
  Uint8List? logo,
  pw.Widget Function(double height)? barcode,
}) {
  final fallback = fonts['amiri'];
  PdfFontPair? pairOf(DesignItem item) =>
      fonts[PrintFont.of(item.font.isEmpty ? font : item.font).id];
  final image = logo == null ? null : pw.MemoryImage(logo);
  final children = <pw.Widget>[];
  for (final item in items) {
    final pw.Widget? child = switch (item.type) {
      DesignItemType.text => () {
          final text = fillTemplate(item.text, values);
          if (text.trim().isEmpty) return null;
          // حافّة الحرف تتجاوز العرض المحسوب بقليل، فيقصّها حدّ المساحة
          // (آخر رقم في سطر ملتصق باليمين). هامش بحجم الخط يمنع ذلك.
          return pw.Padding(
            padding: pw.EdgeInsets.symmetric(horizontal: item.fontPt * 0.12),
            child: pw.Text(
              text,
              textAlign: _textAlign(item.align),
              style: pw.TextStyle(
                fontNormal: pairOf(item)?.regular,
                fontBold: pairOf(item)?.bold,
                fontFallback: [if (fallback != null) fallback.regular],
                fontSize: item.fontPt,
                fontWeight:
                    item.bold ? pw.FontWeight.bold : pw.FontWeight.normal,
              ),
            ),
          );
        }(),
      DesignItemType.logo =>
        image == null ? null : pw.Image(image, width: item.size * width),
      DesignItemType.barcode => barcode?.call(item.size * height),
    };
    if (child == null) continue;
    children.add(pw.Positioned.fill(
      child: pw.Align(alignment: designAlignmentPdf(item), child: child),
    ));
  }
  return pw.SizedBox(
    width: width,
    height: height,
    child: pw.Stack(children: children),
  );
}
