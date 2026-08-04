import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/constants/app_constants.dart';
import '../../features/sales/domain/models/sale_model.dart';
import 'pdf_fonts.dart';
import 'print_service.dart';

/// بناء وطباعة وصل البيع (تيكت حراري 80 مم).
class ReceiptService {
  static const PdfPageFormat receiptFormat = PdfPageFormat(
    80 * PdfPageFormat.mm,
    double.infinity,
    marginLeft: 4 * PdfPageFormat.mm,
    marginRight: 4 * PdfPageFormat.mm,
    marginTop: 5 * PdfPageFormat.mm,
    marginBottom: 8 * PdfPageFormat.mm,
  );

  static final _dateFormat = DateFormat('yyyy-MM-dd  HH:mm');

  static String _money(double value) => value.toStringAsFixed(2);

  static String invoiceNumber(Sale sale) {
    final id = sale.id.replaceAll('-', '');
    return (id.length >= 8 ? id.substring(0, 8) : id).toUpperCase();
  }

  /// ينشئ ملف PDF للوصل.
  ///
  /// [title] عنوان الوصل (وصل بيع / وصل حجز ...).
  /// [extraTotals] أسطر إضافية تُعرض تحت الإجمالي (العربون، الباقي...).
  static Future<Uint8List> buildReceipt(
    Sale sale, {
    String title = 'وصل بيع',
    List<MapEntry<String, String>> extraTotals = const [],
  }) async {
    final theme = await PdfFonts.theme();
    final doc = pw.Document();

    final customerName = sale.customerName?.trim() ?? '';
    final hasCustomer = customerName.isNotEmpty;
    final subtotal = sale.subtotal;

    doc.addPage(
      pw.Page(
        pageFormat: receiptFormat,
        theme: theme,
        textDirection: pw.TextDirection.rtl,
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            mainAxisSize: pw.MainAxisSize.min,
            children: [
              // ترويسة: اسم المحل
              pw.Center(
                child: pw.Text(
                  AppConstants.storeDisplayName,
                  style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
                  textAlign: pw.TextAlign.center,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Center(
                child: pw.Text(title, style: const pw.TextStyle(fontSize: 10)),
              ),
              pw.SizedBox(height: 6),
              _divider(),
              pw.SizedBox(height: 4),

              _infoLine('رقم الفاتورة', invoiceNumber(sale)),
              _infoLine('التاريخ', _dateFormat.format(sale.timestamp)),
              if (hasCustomer) _infoLine('الزبون', customerName),
              if (hasCustomer && sale.customerIsVip)
                pw.Center(
                  child: pw.Container(
                    margin: const pw.EdgeInsets.only(top: 2, bottom: 2),
                    padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(width: 0.8),
                      borderRadius: pw.BorderRadius.circular(4),
                    ),
                    child: pw.Text(
                      'زبون VIP',
                      style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
                    ),
                  ),
                ),
              _infoLine('طريقة الدفع', sale.paymentMethod),

              pw.SizedBox(height: 4),
              _divider(),
              pw.SizedBox(height: 3),

              // رؤوس الأعمدة
              _itemRow(
                name: 'المنتج',
                qty: 'الكمية',
                price: 'السعر',
                total: 'المجموع',
                bold: true,
              ),
              pw.SizedBox(height: 2),
              _divider(dashed: true),
              pw.SizedBox(height: 2),

              ...sale.items.map(
                (item) => pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 3),
                  child: _itemRow(
                    name: item.product.name,
                    qty: '${item.quantity}',
                    price: _money(item.unitPrice),
                    total: _money(item.total),
                  ),
                ),
              ),

              pw.SizedBox(height: 2),
              _divider(),
              pw.SizedBox(height: 4),

              // الوحدة تُكتب في العنوان حتى تبقى القيمة أرقاماً فقط ولا ينكسر
              // السطر بسبب اختلاط الاتجاهين (عربي + أرقام).
              _totalLine('المجموع الفرعي (د.ج)', _money(subtotal)),
              if (sale.discount > 0)
                _totalLine('التخفيض (د.ج)', '- ${_money(sale.discount)}'),
              pw.SizedBox(height: 3),
              _divider(),
              pw.SizedBox(height: 3),
              _totalLine(
                'الإجمالي (د.ج)',
                _money(sale.totalAmount),
                fontSize: 13,
                bold: true,
              ),

              if (extraTotals.isNotEmpty) ...[
                pw.SizedBox(height: 3),
                _divider(dashed: true),
                pw.SizedBox(height: 3),
                ...extraTotals.map((e) => _totalLine(e.key, e.value)),
              ],

              pw.SizedBox(height: 10),
              pw.Center(
                child: pw.Text(
                  'شكرًا لتسوقكم معنا',
                  style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Center(
                child: pw.Text(
                  AppConstants.storeDisplayName,
                  style: const pw.TextStyle(fontSize: 8),
                ),
              ),
            ],
          );
        },
      ),
    );

    return doc.save();
  }

  /// يبني الوصل ويطبعه مباشرة دون أي نافذة تأكيد (عند دعم المنصّة لذلك).
  static Future<bool> printReceipt(
    Sale sale, {
    String title = 'وصل بيع',
    List<MapEntry<String, String>> extraTotals = const [],
  }) async {
    final bytes = await buildReceipt(sale, title: title, extraTotals: extraTotals);
    return PrintService.printPdf(
      bytes: bytes,
      name: 'Facture_${invoiceNumber(sale)}',
      format: receiptFormat,
    );
  }

  static pw.Widget _divider({bool dashed = false}) {
    return pw.Container(
      height: dashed ? 0.5 : 0.8,
      color: dashed ? PdfColors.grey500 : PdfColors.black,
    );
  }

  static pw.Widget _infoLine(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 1.5),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text('$label: ', style: const pw.TextStyle(fontSize: 9)),
          pw.Expanded(
            child: pw.Text(
              value,
              style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _itemRow({
    required String name,
    required String qty,
    required String price,
    required String total,
    bool bold = false,
  }) {
    final style = pw.TextStyle(
      fontSize: 9,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    );
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(child: pw.Text(name, style: style, maxLines: 2)),
        pw.SizedBox(width: 3),
        pw.SizedBox(
          width: 22,
          child: pw.Text(qty, style: style, textAlign: pw.TextAlign.center),
        ),
        pw.SizedBox(
          width: 42,
          child: pw.Text(price, style: style, textAlign: pw.TextAlign.center),
        ),
        pw.SizedBox(
          width: 46,
          child: pw.Text(total, style: style, textAlign: pw.TextAlign.left),
        ),
      ],
    );
  }

  static pw.Widget _totalLine(
    String label,
    String value, {
    double fontSize = 10,
    bool bold = false,
  }) {
    final style = pw.TextStyle(
      fontSize: fontSize,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    );
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 2),
      child: pw.Row(
        children: [
          pw.Text(label, style: style, maxLines: 1),
          pw.SizedBox(width: 6),
          // المساحة المتبقّية كلها للقيمة حتى لا تنكسر على سطرين.
          pw.Expanded(
            child: pw.Text(
              value,
              style: style,
              textAlign: pw.TextAlign.left,
              maxLines: 1,
            ),
          ),
        ],
      ),
    );
  }
}
