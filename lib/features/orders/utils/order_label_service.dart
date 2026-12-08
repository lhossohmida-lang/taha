import 'dart:math' as math;

import 'package:barcode_widget/barcode_widget.dart' as bc;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/constants/app_constants.dart';
import '../../../shared/utils/design_pdf.dart';
import '../../../shared/utils/pdf_fonts.dart';
import '../../../shared/utils/print_service.dart';
import '../../../shared/utils/receipt_service.dart' show PreparedDocument;
import '../../settings/domain/models/print_design.dart';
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

  /// قيم متغيّرات تصميم الملصق لهذه الطلبية.
  static Map<String, String> designValues(StoreOrder order) {
    final c = order.customer;
    final deposit = order.deposit;
    return {
      LabelField.store: AppConstants.storeDisplayName,
      LabelField.number: order.orderNumber,
      LabelField.date: order.createdAt == null
          ? ''
          : _dateFormat.format(order.createdAt!),
      LabelField.type: order.isInquiry ? 'استفسار' : '',
      LabelField.name: c.fullName,
      LabelField.phone: c.phone,
      LabelField.wilaya: c.wilaya,
      LabelField.address: c.address,
      LabelField.fullAddress:
          [c.wilaya, c.address].where((e) => e.trim().isNotEmpty).join(' — '),
      LabelField.notes: c.notes,
      LabelField.count: '${order.totalQuantity}',
      LabelField.total: order.total.toStringAsFixed(2),
      LabelField.deposit: deposit.required <= 0
          ? ''
          : '${deposit.isPaid ? 'عربون مدفوع' : 'عربون مطلوب'}: '
              '${deposit.required.toStringAsFixed(2)}',
    };
  }

  /// ارتفاعا الرأس والأسفل بالملّيمتر بعد حصرهما في الورقة، مع بقاء مكان
  /// للمحتويات.
  static ({double header, double footer}) zoneHeights(
      LabelDesign design, PrintSettings s) {
    final page = s.orderLabelHeightMm - 2 * s.orderLabelMarginMm;
    final footer = math.max(0.0, math.min(design.footer.heightMm, page * 0.6));
    final header = math.max(
        0.0, math.min(design.header.heightMm, page - footer - 18));
    return (header: header, footer: footer);
  }

  static Future<PreparedDocument> build(
    StoreOrder order, {
    required PrintSettings settings,
    PrintDesign? design,
  }) async {
    if (design != null && design.label.enabled) {
      return _buildDesigned(order, settings: settings, design: design);
    }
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
              pw.Expanded(child: _items(order, fs)),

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

  /// أسطر محتويات الطرد، مشتركة بين الملصق الأصلي والمصمَّم.
  static pw.Widget _items(StoreOrder order, double Function(double) fs) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: order.items.map((item) {
        final options = [item.size, item.color].where((e) => e.isNotEmpty);
        return pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 2.5),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Text(
                  options.isEmpty
                      ? item.name
                      : '${item.name}  (${options.join(' / ')})',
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
        );
      }).toList(),
    );
  }

  /// ملصق بتصميم صاحب المحل.
  static Future<PreparedDocument> _buildDesigned(
    StoreOrder order, {
    required PrintSettings settings,
    required PrintDesign design,
  }) async {
    final label = design.label;
    final theme = await PdfFonts.theme(PrintFont.of(label.font));
    final fonts = await PdfFonts.forIds([
      label.font,
      for (final i in [...label.header.items, ...label.footer.items]) i.font,
    ]);
    final pageFormat = format(settings);
    final width = pageFormat.availableWidth;
    final heights = zoneHeights(label, settings);
    final scale = settings.orderLabelFontScale;

    pw.Widget zone(List<DesignItem> items, double heightMm) => designZonePdf(
          width: width,
          height: mmToPt(heightMm),
          items: items,
          values: designValues(order),
          fonts: fonts,
          font: label.font,
          logo: design.logoBytes,
          barcode: (height) => pw.BarcodeWidget(
            barcode: bc.Barcode.code128(),
            data: order.orderNumber,
            width: width * 0.85,
            height: height,
            drawText: false,
          ),
        );

    final doc = pw.Document();
    doc.addPage(pw.Page(
      pageFormat: pageFormat,
      theme: theme,
      textDirection: pw.TextDirection.rtl,
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          if (heights.header > 0) zone(label.header.items, heights.header),
          pw.SizedBox(height: 3),
          pw.Divider(height: 1, thickness: 0.6),
          pw.SizedBox(height: 3),
          pw.Expanded(child: _items(order, (base) => base * scale)),
          pw.Divider(height: 1, thickness: 0.6),
          pw.SizedBox(height: 3),
          if (heights.footer > 0)
            zone(label.footerWithBarcode, heights.footer),
        ],
      ),
    ));
    return PreparedDocument(await doc.save(), pageFormat);
  }

  static Future<bool> printLabel(
    StoreOrder order, {
    required PrintSettings settings,
    PrintDesign? design,
  }) async {
    final doc = await build(order, settings: settings, design: design);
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
