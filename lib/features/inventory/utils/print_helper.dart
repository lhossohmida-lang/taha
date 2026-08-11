import 'package:barcode_widget/barcode_widget.dart' as bc;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/constants/app_constants.dart';
import '../../../shared/utils/pdf_fonts.dart';
import '../../../shared/utils/print_service.dart';
import '../../../shared/utils/receipt_service.dart' show PreparedDocument;
import '../../settings/domain/models/print_settings.dart';
import '../domain/models/product_model.dart';

class PrintHelper {
  /// مقاس الملصق الفعلي كما هو مضبوط في الإعدادات.
  ///
  /// الهوامش صفر هنا عمداً: نتحكّم في الحواف داخلياً عبر Padding مع الإزاحة،
  /// حتى نستطيع تحريك المحتوى في الاتجاهين لمعايرة الطابعة.
  /// الصفحة بارتفاع «الخطوة» لا بارتفاع الملصق.
  ///
  /// طابعة الملصقات تتقدّم بمقدار الصفحة المرسلة. إن أرسلنا 20 مم والخطوة
  /// الحقيقية أكبر، تخرج ملصقات فارغة بين كل طباعتين. الخطوة تُضبط من
  /// الإعدادات وتُقاس من بداية ملصق إلى بداية الذي يليه.
  static PdfPageFormat ticketFormat(PrintSettings s) => PdfPageFormat(
        mmToPt(s.ticketWidthMm),
        mmToPt(s.effectiveTicketHeightMm),
        marginAll: 0,
      );

  /// يبني تيكت الباركود ليملأ الملصق تماماً ويكون المحتوى في وسطه.
  ///
  /// [copies] عدد النسخ — كل نسخة صفحة مستقلّة بنفس المقاس.
  static Future<PreparedDocument> buildBarcodeTicket(
    Product product, {
    required PrintSettings settings,
    int copies = 1,
  }) async {
    final theme = await PdfFonts.theme();
    final doc = pw.Document();
    final format = ticketFormat(settings);
    final margin = mmToPt(settings.ticketMarginMm);
    // المحتوى محصور في ارتفاع الملصق، وما زاد من الخطوة يبقى فراغ الفجوة.
    final labelHeight = mmToPt(settings.ticketHeightMm);

    pw.Widget buildContent() {
      return pw.Stack(
        children: [
          // إطار المعايرة: يرسم حدود الملصق كما يفهمها التطبيق.
          // إن خرج الإطار عن الملصق الحقيقي فالإزاحة تحتاج ضبطاً.
          if (settings.ticketShowFrame)
            pw.Positioned(
              left: 0,
              top: 0,
              child: pw.Container(
                width: format.width,
                height: labelHeight,
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(width: 0.5, color: PdfColors.grey600),
                ),
              ),
            ),
          pw.SizedBox(
            height: labelHeight,
            child: pw.Padding(
            padding: pw.EdgeInsets.only(
              left: margin + mmToPt(settings.ticketOffsetXMm),
              right: margin - mmToPt(settings.ticketOffsetXMm),
              top: margin + mmToPt(settings.ticketOffsetYMm),
              bottom: margin - mmToPt(settings.ticketOffsetYMm),
            ),
            child: pw.Column(
              // المحتوى في وسط الملصق رأسياً وأفقياً، لا في زاويته.
              mainAxisAlignment: pw.MainAxisAlignment.center,
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                if (settings.ticketShowStoreName)
                  pw.Text(
                    AppConstants.storeDisplayName,
                    style: pw.TextStyle(fontSize: settings.ticketCodeFontPt * 0.85),
                    maxLines: 1,
                    overflow: pw.TextOverflow.clip,
                    textAlign: pw.TextAlign.center,
                  ),

                // اسم المنتج
                pw.Text(
                  product.name,
                  style: pw.TextStyle(
                    fontSize: settings.ticketNameFontPt,
                    fontWeight: pw.FontWeight.bold,
                  ),
                  textAlign: pw.TextAlign.center,
                  maxLines: 1,
                  overflow: pw.TextOverflow.clip,
                ),

                pw.SizedBox(height: 1),

                // الباركود يأخذ المساحة المتبقّية فلا يتجاوز المحتوى الملصق أبداً
                pw.Expanded(
                  child: pw.BarcodeWidget(
                    barcode: bc.Barcode.code128(),
                    data: product.barcode,
                    drawText: false,
                    margin: pw.EdgeInsets.zero,
                  ),
                ),

                pw.SizedBox(height: 0.5),

                pw.Text(
                  product.barcode,
                  style: pw.TextStyle(
                    fontSize: settings.ticketCodeFontPt,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 0.4,
                  ),
                  maxLines: 1,
                ),

                if (settings.ticketShowPrice) ...[
                  pw.SizedBox(height: 0.5),
                  pw.Text(
                    '${product.sellPrice.toStringAsFixed(2)} DA',
                    style: pw.TextStyle(
                      fontSize: settings.ticketPriceFontPt,
                      fontWeight: pw.FontWeight.bold,
                    ),
                    maxLines: 1,
                  ),
                ],
              ],
            ),
          ),
          ),
        ],
      );
    }

    for (int i = 0; i < copies.clamp(1, 200); i++) {
      doc.addPage(
        pw.Page(
          pageFormat: format,
          theme: theme,
          textDirection: pw.TextDirection.rtl,
          build: (context) => buildContent(),
        ),
      );
    }

    return PreparedDocument(await doc.save(), format);
  }

  static Future<bool> printBarcodeTicket(
    Product product, {
    required PrintSettings settings,
    int copies = 1,
  }) async {
    final doc = await buildBarcodeTicket(product, settings: settings, copies: copies);
    return PrintService.printPdf(
      bytes: doc.bytes,
      name: 'Ticket_${product.barcode}',
      format: doc.format,
      // طابعة الملصقات قد تكون غير طابعة الوصولات.
      printerName: settings.ticketPrinter.trim().isNotEmpty
          ? settings.ticketPrinter
          : settings.receiptPrinter,
    );
  }
}
