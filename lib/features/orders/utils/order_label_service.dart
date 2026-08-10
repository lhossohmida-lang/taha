import 'package:barcode_widget/barcode_widget.dart' as bc;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/constants/app_constants.dart';
import '../../../shared/utils/pdf_fonts.dart';
import '../../../shared/utils/print_service.dart';
import '../../../shared/utils/receipt_service.dart' show PreparedDocument;
import '../../settings/domain/models/print_settings.dart';
import '../domain/models/order_model.dart';

/// ملصق طلبية المتجر الإلكتروني — يُلصق على الطرد.
class OrderLabelService {
  static final _dateFormat = DateFormat('yyyy-MM-dd HH:mm');

  static PdfPageFormat format(PrintSettings s) => PdfPageFormat(
        mmToPt(s.orderLabelWidthMm),
        mmToPt(s.orderLabelHeightMm),
        marginAll: mmToPt(s.orderLabelMarginMm),
      );

  static Future<PreparedDocument> build(
    StoreOrder order, {
    required PrintSettings settings,
  }) async {
    final theme = await PdfFonts.theme();
    final doc = pw.Document();
    final pageFormat = format(settings);
    final scale = settings.orderLabelFontScale;
    double fs(double base) => base * scale;

    doc.addPage(
      pw.Page(
        pageFormat: pageFormat,
        theme: theme,
        textDirection: pw.TextDirection.rtl,
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              // ── الترويسة ──
              pw.Container(
                padding: const pw.EdgeInsets.only(bottom: 4),
                decoration: const pw.BoxDecoration(
                  border: pw.Border(bottom: pw.BorderSide(width: 1.2)),
                ),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(AppConstants.storeDisplayName,
                              style: pw.TextStyle(
                                  fontSize: fs(11), fontWeight: pw.FontWeight.bold)),
                          pw.Text(
                            order.createdAt != null
                                ? _dateFormat.format(order.createdAt!)
                                : '',
                            style: pw.TextStyle(fontSize: fs(7)),
                          ),
                        ],
                      ),
                    ),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text(order.orderNumber,
                            style: pw.TextStyle(
                                fontSize: fs(13), fontWeight: pw.FontWeight.bold)),
                        if (order.isInquiry)
                          pw.Text('استفسار', style: pw.TextStyle(fontSize: fs(8))),
                      ],
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 6),

              // ── المرسَل إليها ──
              pw.Text('المرسَل إليها',
                  style: pw.TextStyle(fontSize: fs(7), color: PdfColors.grey700)),
              pw.SizedBox(height: 2),
              pw.Text(order.customer.fullName,
                  style: pw.TextStyle(fontSize: fs(15), fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 3),
              pw.Text(order.customer.phone,
                  style: pw.TextStyle(
                      fontSize: fs(14), fontWeight: pw.FontWeight.bold, letterSpacing: 1)),
              pw.SizedBox(height: 4),
              pw.Text(
                [order.customer.wilaya, order.customer.address]
                    .where((e) => e.trim().isNotEmpty)
                    .join(' — '),
                style: pw.TextStyle(fontSize: fs(10)),
                maxLines: 3,
              ),
              if (order.customer.notes.trim().isNotEmpty) ...[
                pw.SizedBox(height: 3),
                pw.Text('ملاحظة: ${order.customer.notes}',
                    style: pw.TextStyle(fontSize: fs(8)), maxLines: 2),
              ],

              pw.SizedBox(height: 6),
              pw.Divider(height: 1, thickness: 0.6),
              pw.SizedBox(height: 4),

              // ── المنتجات ──
              pw.Text('المحتويات (${order.totalQuantity} قطعة)',
                  style: pw.TextStyle(fontSize: fs(7), color: PdfColors.grey700)),
              pw.SizedBox(height: 3),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: order.items
                      .map((item) => pw.Padding(
                            padding: const pw.EdgeInsets.only(bottom: 2.5),
                            child: pw.Row(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Expanded(
                                  child: pw.Text(
                                    item.name +
                                        ([
                                          if (item.size.isNotEmpty) 'مقاس ${item.size}',
                                          if (item.color.isNotEmpty) item.color,
                                        ].isEmpty
                                            ? ''
                                            : '  (${[
                                                if (item.size.isNotEmpty) item.size,
                                                if (item.color.isNotEmpty) item.color,
                                              ].join(' / ')})'),
                                    style: pw.TextStyle(fontSize: fs(9)),
                                    maxLines: 2,
                                  ),
                                ),
                                pw.SizedBox(width: 4),
                                pw.Text('×${item.qty}',
                                    style: pw.TextStyle(
                                        fontSize: fs(9), fontWeight: pw.FontWeight.bold)),
                              ],
                            ),
                          ))
                      .toList(),
                ),
              ),

              pw.Divider(height: 1, thickness: 0.6),
              pw.SizedBox(height: 3),

              // ── المبلغ ──
              pw.Row(
                children: [
                  pw.Text('المبلغ (د.ج)',
                      style: pw.TextStyle(
                          fontSize: fs(12), fontWeight: pw.FontWeight.bold)),
                  pw.SizedBox(width: 6),
                  pw.Expanded(
                    child: pw.Text(order.total.toStringAsFixed(2),
                        style: pw.TextStyle(
                            fontSize: fs(16), fontWeight: pw.FontWeight.bold),
                        textAlign: pw.TextAlign.left,
                        maxLines: 1),
                  ),
                ],
              ),
              if (order.deposit.required > 0)
                pw.Row(
                  children: [
                    pw.Text(
                      order.deposit.isPaid
                          ? 'عربون مدفوع: ${order.deposit.required.toStringAsFixed(2)}'
                          : 'عربون مطلوب: ${order.deposit.required.toStringAsFixed(2)}',
                      style: pw.TextStyle(fontSize: fs(8)),
                    ),
                  ],
                ),

              pw.SizedBox(height: 5),
              pw.Center(
                child: pw.BarcodeWidget(
                  barcode: bc.Barcode.code128(),
                  data: order.orderNumber,
                  width: pageFormat.availableWidth * 0.85,
                  height: mmToPt(10),
                  drawText: false,
                ),
              ),
              pw.SizedBox(height: 1),
              pw.Center(
                child: pw.Text(order.orderNumber,
                    style: pw.TextStyle(fontSize: fs(7), letterSpacing: 0.5)),
              ),
            ],
          );
        },
      ),
    );

    return PreparedDocument(await doc.save(), pageFormat);
  }

  static Future<bool> printLabel(
    StoreOrder order, {
    required PrintSettings settings,
  }) async {
    final doc = await build(order, settings: settings);
    return PrintService.printPdf(
      bytes: doc.bytes,
      name: 'Label_${order.orderNumber}',
      format: doc.format,
      printerName: settings.orderLabelPrinter.trim().isNotEmpty
          ? settings.orderLabelPrinter
          : settings.receiptPrinter,
    );
  }
}
