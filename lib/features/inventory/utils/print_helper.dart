import 'package:barcode_widget/barcode_widget.dart' as bc;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/constants/app_constants.dart';
import '../../../shared/utils/design_pdf.dart';
import '../../../shared/utils/pdf_fonts.dart';
import '../../../shared/utils/print_service.dart';
import '../../../shared/utils/receipt_service.dart' show PreparedDocument;
import '../../settings/domain/models/print_design.dart';
import '../../settings/domain/models/print_settings.dart';
import '../domain/models/product_model.dart';

class PrintHelper {
  /// عدد وحدات (modules) رمز Code128 لهذه البيانات.
  ///
  /// الوحدة هي أرفع خط في الباركود. عددها يحدّد العرض المطلوب: الأرقام
  /// ذات الطول الفردي أعرض لأن Code128 يبدّل المجموعة للرقم الأخير.
  static int moduleCount(String data) {
    // مكتبة الباركود لا تُصدّر Barcode1D، فنستنتج عدد الوحدات من الرسم:
    // نرسم الرمز بعرض 1، فيصير أرفع خط = 1 ÷ عدد الوحدات.
    final elements = bc.Barcode.code128()
        .make(data, width: 1, height: 1, drawText: false)
        .whereType<bc.BarcodeBar>()
        .where((e) => e.width > 0);
    if (elements.isEmpty) return 0;
    final min = elements.map((e) => e.width).reduce((a, b) => a < b ? a : b);
    if (min <= 0) return 0;
    return (1 / min).round();
  }

  /// عرض الباركود مقرّباً إلى عدد صحيح من نقاط الطابعة، بالنقاط (pt).
  ///
  /// هذا جوهر قراءة الباركود على طابعة 203 نقطة/بوصة: إن كان عرض الوحدة
  /// كسراً من النقطة (2.1 نقطة مثلاً) يقرّب المحرّك بعض الخطوط إلى 2 وبعضها
  /// إلى 3، فتتفاوت السماكات ويعجز الماسح عن القراءة. بتثبيت الوحدة على
  /// عدد صحيح من النقاط تخرج كل الخطوط متساوية تماماً.
  ///
  /// يترك أيضاً منطقة صامتة (quiet zone) لا تقلّ عن 10 وحدات كل جانب كما
  /// يشترط معيار Code128 — بدونها لا يُقرأ الرمز مهما كان واضحاً.
  static double snappedBarcodeWidthPt({
    required String data,
    required double labelWidthMm,
    required double dpi,
  }) {
    final modules = moduleCount(data);
    if (modules <= 0) return mmToPt(labelWidthMm);

    final dotMm = 25.4 / dpi;
    // (الوحدات + 20 للمنطقة الصامتة) × الوحدة ≤ عرض الملصق
    final maxDotsPerModule = labelWidthMm / ((modules + 20) * dotMm);

    // نقطة واحدة لكل وحدة هو الحدّ الأدنى المطلق؛ أقل منه لا يُطبع أصلاً.
    final k = maxDotsPerModule.floor().clamp(1, 20);
    return mmToPt(modules * k * dotMm);
  }

  /// عدد نقاط الطابعة لكل وحدة باركود — مقياس جودة القراءة.
  ///
  /// * 3 فأكثر: يُقرأ بسرعة ومن مسافة، ويتحمّل تمدّد الحبر الحراري.
  /// * 2: يُطبع لكنه حدّي — أي تمدّد أو اهتزاز يمنع القراءة. هذا سبب
  ///   «منتجات تُقرأ وأخرى لا تُقرأ أبداً»: الرموز الطويلة تسقط إلى 2.
  /// * أقل من 2: خطوط ملتصقة لا تُقرأ إطلاقاً.
  static int dotsPerModule({
    required String data,
    required double labelWidthMm,
    required double dpi,
  }) {
    final modules = moduleCount(data);
    if (modules <= 0) return 0;
    final dotMm = 25.4 / dpi;
    return (labelWidthMm / ((modules + 20) * dotMm)).floor();
  }

  /// أطول رمز رقمي يخرج بجودة [minDots] على هذا الملصق.
  static int maxDigitsFor({
    required double labelWidthMm,
    required double dpi,
    int minDots = 3,
  }) {
    var best = 0;
    for (var n = 4; n <= 20; n++) {
      final sample = '1' * n;
      if (dotsPerModule(data: sample, labelWidthMm: labelWidthMm, dpi: dpi) >=
          minDots) {
        best = n;
      }
    }
    return best;
  }

  /// هل يخرج هذا الباركود مقروءاً على هذا الملصق؟
  ///
  /// أقل من نقطتين لكل وحدة = خطوط ملتصقة لا تُقرأ.
  static bool isReadable({
    required String data,
    required double labelWidthMm,
    required double dpi,
  }) =>
      dotsPerModule(data: data, labelWidthMm: labelWidthMm, dpi: dpi) >= 2;

  /// هل يُقرأ بسرعة ومن مسافة (لا مجرّد «يُطبع»)؟
  static bool isFastToScan({
    required String data,
    required double labelWidthMm,
    required double dpi,
  }) =>
      dotsPerModule(data: data, labelWidthMm: labelWidthMm, dpi: dpi) >= 3;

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

  /// قيم متغيّرات تصميم التيكت لهذا المنتج.
  static Map<String, String> designValues(Product product) => {
        TicketField.store: AppConstants.storeDisplayName,
        TicketField.name: product.name,
        TicketField.code: product.barcode,
        TicketField.price: '${product.sellPrice.toStringAsFixed(2)} DA',
        TicketField.category: product.category,
      };

  /// يبني تيكت الباركود ليملأ الملصق تماماً ويكون المحتوى في وسطه.
  ///
  /// [copies] عدد النسخ — كل نسخة صفحة مستقلّة بنفس المقاس.
  /// [design] تصميم المالك إن كان مفعّلاً، وإلا الشكل الكلاسيكي.
  static Future<PreparedDocument> buildBarcodeTicket(
    Product product, {
    required PrintSettings settings,
    int copies = 1,
    PrintDesign? design,
  }) async {
    final custom = design != null && design.ticket.enabled ? design : null;
    final theme = await PdfFonts.theme(PrintFont.of(custom?.ticket.font));
    final fonts = custom == null
        ? const <String, PdfFontPair>{}
        : await PdfFonts.forIds(
            [custom.ticket.font, for (final i in custom.ticket.items) i.font]);
    final doc = pw.Document();
    final format = ticketFormat(settings);
    final margin = mmToPt(settings.ticketMarginMm);
    // المحتوى محصور في ارتفاع الملصق، وما زاد من الخطوة يبقى فراغ الفجوة.
    final labelHeight = mmToPt(settings.ticketHeightMm);

    // عرض الباركود يُحسب مرّة واحدة قبل البناء.
    final barcodeWidth = snappedBarcodeWidthPt(
      data: product.barcode,
      labelWidthMm: settings.ticketWidthMm,
      dpi: settings.ticketDpi,
    );

    pw.Widget barcodeOf(double height) => pw.SizedBox(
          width: barcodeWidth,
          height: height,
          child: pw.BarcodeWidget(
            barcode: bc.Barcode.code128(),
            data: product.barcode,
            drawText: false,
            margin: pw.EdgeInsets.zero,
          ),
        );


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
            child: custom != null
                ? designZonePdf(
                    width: format.width - 2 * margin,
                    height: labelHeight - 2 * margin,
                    items: custom.ticket.withBarcode,
                    values: designValues(product),
                    fonts: fonts,
                    font: custom.ticket.font,
                    logo: custom.logoBytes,
                    barcode: barcodeOf,
                  )
                : pw.Column(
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

                pw.SizedBox(height: 0.5),

                // الباركود بعرض مقرّب إلى نقاط الطابعة، وما تبقّى حوله
                // منطقة صامتة. لا نمدّه ليملأ العرض: المدّ يجعل الوحدة
                // كسراً من النقطة فتتفاوت سماكة الخطوط ولا يُقرأ الرمز.
                //
                // ويأخذ أكبر ارتفاع ممكن: كل مليمتر إضافي يعني أسطر مسح
                // أكثر يجرّبها الماسح، وهذا ما يُنقذ الرموز الحدّية.
                pw.Expanded(
                  child: pw.Center(
                    child: pw.SizedBox(
                      width: barcodeWidth,
                      child: pw.BarcodeWidget(
                        barcode: bc.Barcode.code128(),
                        data: product.barcode,
                        drawText: false,
                        margin: pw.EdgeInsets.zero,
                      ),
                    ),
                  ),
                ),

                pw.SizedBox(height: 0.3),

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
                  pw.SizedBox(height: 0.3),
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
    PrintDesign? design,
  }) async {
    final doc = await buildBarcodeTicket(product,
        settings: settings, copies: copies, design: design);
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
