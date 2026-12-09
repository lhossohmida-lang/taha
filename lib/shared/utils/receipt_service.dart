import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/constants/app_constants.dart';
import '../../features/inventory/utils/print_helper.dart';
import '../../features/sales/domain/models/sale_model.dart';
import '../../features/settings/domain/models/print_design.dart';
import '../../features/settings/domain/models/print_settings.dart';
import 'design_pdf.dart';
import 'pdf_fonts.dart';
import 'print_service.dart';
import 'receipt_code.dart';

/// مستند جاهز للطباعة: البايتات + المقاس النهائي الفعلي للورقة.
class PreparedDocument {
  final Uint8List bytes;
  final PdfPageFormat format;

  const PreparedDocument(this.bytes, this.format);

  double get widthMm => ptToMm(format.width);
  double get heightMm => ptToMm(format.height);
}

/// بناء وطباعة وصل البيع على ورق لفّة.
class ReceiptService {
  static final _dateFormat = DateFormat('yyyy-MM-dd  HH:mm');

  static String _money(double value) => value.toStringAsFixed(2);

  static String invoiceNumber(Sale sale) {
    final id = sale.id.replaceAll('-', '');
    return (id.length >= 8 ? id.substring(0, 8) : id).toUpperCase();
  }

  /// قيم متغيّرات تصميم الوصل لهذه الفاتورة.
  static Map<String, String> designValues(Sale sale, String title) {
    final customer = sale.customerName?.trim() ?? '';
    return {
      ReceiptField.store: AppConstants.storeDisplayName,
      ReceiptField.title: title,
      ReceiptField.invoice: invoiceNumber(sale),
      ReceiptField.date: _dateFormat.format(sale.timestamp),
      ReceiptField.customer: customer,
      ReceiptField.vip:
          customer.isNotEmpty && sale.customerIsVip ? 'زبون VIP' : '',
      ReceiptField.payment: sale.paymentMethod,
      ReceiptField.total: '${_money(sale.totalAmount)} د.ج',
    };
  }

  /// يبني الوصل ويرجع طول الورقة الحقيقي.
  ///
  /// نمرّر ارتفاعاً لا نهائياً فتحسبه حزمة pdf من المحتوى، ثم نقرأ القيمة
  /// المحسوبة من `page.pageFormat` بعد الحفظ. هكذا يخرج الورق بطول الوصل
  /// تماماً بلا أي زيادة.
  static Future<PreparedDocument> buildReceipt(
    Sale sale, {
    required PrintSettings settings,
    String title = 'وصل بيع',
    List<MapEntry<String, String>> extraTotals = const [],
    PrintDesign? design,
    List<String> notes = const [],
    String totalLabel = 'الإجمالي (د.ج)',
    bool showSubtotal = true,
  }) async {
    final custom = design != null && design.receipt.enabled ? design : null;
    // خط الوصل كله من التصميم (الجدول والمجاميع أيضاً).
    final theme = await PdfFonts.theme(PrintFont.of(custom?.receipt.font));
    // الخطوط الأخرى أعرض من أميري: عمود الكمية يتّسع كي لا ينكسر عنوانه.
    final wideColumns =
        custom != null && PrintFont.of(custom.receipt.font) != PrintFont.amiri;
    final fonts = custom == null
        ? const <String, PdfFontPair>{}
        : await PdfFonts.forIds([
            custom.receipt.font,
            for (final z in [custom.receipt.header, custom.receipt.footer])
              for (final i in z.items) i.font,
          ]);
    final contentWidth = mmToPt(settings.receiptWidthMm -
        settings.receiptMarginLeftMm -
        settings.receiptMarginRightMm);
    pw.Widget zone(DesignZone z) => designZonePdf(
          width: contentWidth,
          height: mmToPt(z.heightMm),
          items: z.items,
          values: designValues(sale, title),
          fonts: fonts,
          font: custom?.receipt.font ?? 'amiri',
          logo: custom?.logoBytes,
        );
    final doc = pw.Document();

    final scale = settings.receiptFontScale;
    double fs(double base) => base * scale;

    final customerName = sale.customerName?.trim() ?? '';
    final hasCustomer = customerName.isNotEmpty;
    final subtotal = sale.subtotal;
    // باركود آخر الوصل: يُمسح لاحقاً فيفتح الفاتورة في مكانها. عرض كل خط
    // فيه عدد صحيح من نقاط الطابعة الحرارية، وإلّا لم يُقرأ.
    final code = ReceiptCode.encode(sale.id);
    final barcodeWidth = code == null
        ? 0.0
        : math.min(
            contentWidth,
            PrintHelper.snappedBarcodeWidthPt(
              data: code,
              labelWidthMm: math.min(58.0, ptToMm(contentWidth) + 7.5),
              dpi: 203,
            ),
          );

    final page = pw.Page(
      pageFormat: PdfPageFormat(
        mmToPt(settings.receiptWidthMm),
        double.infinity,
        marginLeft: mmToPt(settings.receiptMarginLeftMm),
        marginRight: mmToPt(settings.receiptMarginRightMm),
        marginTop: mmToPt(settings.receiptMarginTopMm),
        // الهامش السفلي = مسافة التغذية بعد آخر سطر قبل القطع.
        marginBottom: mmToPt(settings.receiptFeedMm),
      ),
      theme: theme,
      textDirection: pw.TextDirection.rtl,
      build: (context) {
        return pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          mainAxisSize: pw.MainAxisSize.min,
          children: [
            if (custom != null) ...[
              if (custom.receipt.header.heightMm > 0) zone(custom.receipt.header),
            ] else ...[
            pw.Center(
              child: pw.Text(
                AppConstants.storeDisplayName,
                style: pw.TextStyle(fontSize: fs(13), fontWeight: pw.FontWeight.bold),
                textAlign: pw.TextAlign.center,
              ),
            ),
            pw.SizedBox(height: 2),
            pw.Center(child: pw.Text(title, style: pw.TextStyle(fontSize: fs(9)))),
            pw.SizedBox(height: 5),
            _divider(),
            pw.SizedBox(height: 3),

            _infoLine('رقم الفاتورة', invoiceNumber(sale), fs),
            _infoLine('التاريخ', _dateFormat.format(sale.timestamp), fs),
            if (hasCustomer) _infoLine('الزبون', customerName, fs),
            if (hasCustomer && sale.customerIsVip)
              pw.Center(
                child: pw.Container(
                  margin: const pw.EdgeInsets.symmetric(vertical: 2),
                  padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(width: 0.8),
                    borderRadius: pw.BorderRadius.circular(3),
                  ),
                  child: pw.Text('زبون VIP',
                      style: pw.TextStyle(fontSize: fs(8), fontWeight: pw.FontWeight.bold)),
                ),
              ),
            _infoLine('طريقة الدفع', sale.paymentMethod, fs),
            ],

            pw.SizedBox(height: 3),
            _divider(),
            pw.SizedBox(height: 2),

            _itemRow('المنتج', 'الكمية', 'السعر', 'المجموع', fs,
                bold: true, wide: wideColumns),
            pw.SizedBox(height: 1.5),
            _divider(dashed: true),
            pw.SizedBox(height: 1.5),

            ...sale.items.map(
              (item) => pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 2.5),
                child: _itemRow(
                  item.product.name,
                  '${item.quantity}',
                  _money(item.unitPrice),
                  _money(item.total),
                  fs,
                  wide: wideColumns,
                ),
              ),
            ),

            pw.SizedBox(height: 2),
            _divider(),
            pw.SizedBox(height: 3),

            // سطور حرّة (وصل الاستبدال والإرجاع): تلتفّ، فلا يُقصّ اسم طويل.
            if (notes.isNotEmpty) ...[
              for (final note in notes)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 2),
                  child: pw.Text(note,
                      style: pw.TextStyle(
                          fontSize: fs(8.5), fontWeight: pw.FontWeight.bold)),
                ),
              pw.SizedBox(height: 1),
              _divider(dashed: true),
              pw.SizedBox(height: 3),
            ],

            if (showSubtotal) ...[
              _totalLine('المجموع الفرعي (د.ج)', _money(subtotal), fs),
              if (sale.discount > 0)
                _totalLine('التخفيض (د.ج)', '- ${_money(sale.discount)}', fs),
              pw.SizedBox(height: 2),
              _divider(),
              pw.SizedBox(height: 2),
            ],
            _totalLine(totalLabel, _money(sale.totalAmount), fs,
                fontSize: 12, bold: true),

            if (extraTotals.isNotEmpty) ...[
              pw.SizedBox(height: 2),
              _divider(dashed: true),
              pw.SizedBox(height: 2),
              ...extraTotals.map((e) => _totalLine(e.key, e.value, fs)),
            ],

            if (custom != null) ...[
              if (custom.receipt.footer.heightMm > 0) ...[
                pw.SizedBox(height: 3),
                zone(custom.receipt.footer),
              ],
            ] else ...[
              pw.SizedBox(height: 7),
              pw.Center(
                child: pw.Text('شكرًا لتسوقكم معنا',
                    style: pw.TextStyle(fontSize: fs(9), fontWeight: pw.FontWeight.bold)),
              ),
            ],

            if (code != null) ...[
              pw.SizedBox(height: 7),
              pw.Center(
                child: pw.SizedBox(
                  width: barcodeWidth,
                  height: mmToPt(13),
                  child: pw.BarcodeWidget(
                    barcode: pw.Barcode.code128(),
                    data: code,
                    textStyle: const pw.TextStyle(fontSize: 7),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );

    doc.addPage(page);
    final bytes = await doc.save();

    // بعد الحفظ صار الارتفاع محسوباً فعلياً بدل اللانهاية.
    final actual = page.pageFormat;
    return PreparedDocument(bytes, actual);
  }

  /// يبني الوصل ويطبعه على المقاس المحسوب بالضبط.
  static Future<bool> printReceipt(
    Sale sale, {
    required PrintSettings settings,
    String title = 'وصل بيع',
    List<MapEntry<String, String>> extraTotals = const [],
    PrintDesign? design,
    List<String> notes = const [],
    String totalLabel = 'الإجمالي (د.ج)',
    bool showSubtotal = true,
  }) async {
    final doc = await buildReceipt(sale,
        settings: settings,
        title: title,
        extraTotals: extraTotals,
        design: design,
        notes: notes,
        totalLabel: totalLabel,
        showSubtotal: showSubtotal);
    return PrintService.printPdf(
      bytes: doc.bytes,
      name: 'Facture_${invoiceNumber(sale)}',
      format: doc.format,
      printerName: settings.receiptPrinter,
    );
  }

  static pw.Widget _divider({bool dashed = false}) => pw.Container(
        height: dashed ? 0.4 : 0.7,
        color: dashed ? PdfColors.grey600 : PdfColors.black,
      );

  static pw.Widget _infoLine(String label, String value, double Function(double) fs) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 1.2),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text('$label: ', style: pw.TextStyle(fontSize: fs(8.5))),
          pw.Expanded(
            child: pw.Text(value,
                style: pw.TextStyle(fontSize: fs(8.5), fontWeight: pw.FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  static pw.Widget _itemRow(
    String name,
    String qty,
    String price,
    String total,
    double Function(double) fs, {
    bool bold = false,
    bool wide = false,
  }) {
    final style = pw.TextStyle(
      fontSize: fs(8.5),
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    );
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(child: pw.Text(name, style: style, maxLines: 2)),
        pw.SizedBox(width: 3),
        pw.SizedBox(
            width: fs(wide ? 27 : 20),
            child: pw.Text(qty, style: style, textAlign: pw.TextAlign.center)),
        pw.SizedBox(
            width: fs(wide ? 36 : 38),
            child: pw.Text(price, style: style, textAlign: pw.TextAlign.center)),
        pw.SizedBox(
            width: fs(42),
            child: pw.Text(total, style: style, textAlign: pw.TextAlign.left)),
      ],
    );
  }

  static pw.Widget _totalLine(
    String label,
    String value,
    double Function(double) fs, {
    double fontSize = 9.5,
    bool bold = false,
  }) {
    final style = pw.TextStyle(
      fontSize: fs(fontSize),
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    );
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 1.5),
      child: pw.Row(
        children: [
          pw.Text(label, style: style, maxLines: 1),
          pw.SizedBox(width: 5),
          pw.Expanded(
            child: pw.Text(value, style: style, textAlign: pw.TextAlign.left, maxLines: 1),
          ),
        ],
      ),
    );
  }
}
