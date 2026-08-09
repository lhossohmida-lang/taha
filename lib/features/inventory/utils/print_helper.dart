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
  static PdfPageFormat ticketFormat(PrintSettings s) => PdfPageFormat(
        mmToPt(s.ticketWidthMm),
        mmToPt(s.ticketHeightMm),
        marginAll: mmToPt(s.ticketMarginMm),
      );

  /// يبني تيكت الباركود بحيث يملأ الملصق تماماً بلا زيادة ولا نقصان.
  ///
  /// المقاس ثابت (لا لانهاية) لأن الملصق مقصوص مسبقاً، والمحتوى يُوزَّع
  /// داخله بـ Expanded حتى لا يتجاوزه ولا يترك فراغاً.
  static Future<PreparedDocument> buildBarcodeTicket(
    Product product, {
    required PrintSettings settings,
  }) async {
    final theme = await PdfFonts.theme();
    final doc = pw.Document();
    final format = ticketFormat(settings);

    doc.addPage(
      pw.Page(
        pageFormat: format,
        theme: theme,
        textDirection: pw.TextDirection.rtl,
        build: (context) {
          return pw.Column(
            mainAxisAlignment: pw.MainAxisAlignment.center,
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              if (settings.ticketShowStoreName)
                pw.Text(
                  AppConstants.storeDisplayName,
                  style: pw.TextStyle(fontSize: settings.ticketCodeFontPt * 0.85),
                  maxLines: 1,
                  overflow: pw.TextOverflow.clip,
                ),

              // اسم المنتج — أوضح عنصر بعد الباركود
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

              // الباركود يأخذ كل المساحة المتبقّية بعد النصوص.
              //
              // كان بارتفاع ثابت، فإذا كبرت الخطوط أو صغر الملصق تتجاوز
              // القائمة الارتفاع المتاح ويسقط آخر عنصر (السعر) بلا أي خطأ.
              // Expanded يجعل المجموع مساوياً للارتفاع دائماً، ويكبّر
              // الباركود إلى أقصى حد ممكن فيصير أوضح للقراءة.
              pw.Expanded(
                child: pw.BarcodeWidget(
                  barcode: bc.Barcode.code128(),
                  data: product.barcode,
                  drawText: false, // نكتب الأرقام بأنفسنا بحجم نتحكّم فيه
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
          );
        },
      ),
    );

    return PreparedDocument(await doc.save(), format);
  }

  static Future<bool> printBarcodeTicket(
    Product product, {
    required PrintSettings settings,
  }) async {
    final doc = await buildBarcodeTicket(product, settings: settings);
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
