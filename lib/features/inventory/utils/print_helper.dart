import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:barcode_widget/barcode_widget.dart' as bc;

import '../../../core/constants/app_constants.dart';
import '../../../shared/utils/pdf_fonts.dart';
import '../../../shared/utils/print_service.dart';
import '../domain/models/product_model.dart';

class PrintHelper {
  /// حجم تيكت الباركود: 50 مم × 30 مم.
  static const PdfPageFormat ticketFormat = PdfPageFormat(
    50 * PdfPageFormat.mm,
    30 * PdfPageFormat.mm,
    marginAll: 2,
  );

  static Future<void> printBarcodeTicket(Product product) async {
    final bytes = await buildBarcodeTicket(product);
    await PrintService.printPdf(
      bytes: bytes,
      name: 'Barcode_${product.barcode}',
      format: ticketFormat,
    );
  }

  static Future<Uint8List> buildBarcodeTicket(Product product) async {
    final theme = await PdfFonts.theme();
    final doc = pw.Document();

    doc.addPage(
      pw.Page(
        pageFormat: ticketFormat,
        theme: theme,
        textDirection: pw.TextDirection.rtl,
        build: (pw.Context context) {
          return pw.Center(
            child: pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.center,
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Text(
                  AppConstants.storeDisplayName,
                  style: const pw.TextStyle(fontSize: 5),
                  textAlign: pw.TextAlign.center,
                  maxLines: 1,
                ),
                pw.SizedBox(height: 1),
                pw.Text(
                  product.name,
                  style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
                  textAlign: pw.TextAlign.center,
                  maxLines: 2,
                ),
                pw.SizedBox(height: 3),
                pw.BarcodeWidget(
                  barcode: bc.Barcode.code128(),
                  data: product.barcode,
                  width: 120,
                  height: 32,
                  drawText: true,
                  textPadding: 3,
                  // خط أصغر: ارتفاع سطر Amiri أكبر من Courier الافتراضي،
                  // والقيمة الكبيرة تجعل الأرقام تركب فوق أعمدة الباركود.
                  textStyle: pw.TextStyle(
                    font: PdfFonts.bold,
                    fontSize: 6,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  '${product.sellPrice.toStringAsFixed(2)} DZD',
                  style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
                ),
              ],
            ),
          );
        },
      ),
    );

    return doc.save();
  }
}
