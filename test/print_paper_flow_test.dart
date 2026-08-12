@TestOn('windows')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/inventory/domain/models/product_model.dart';
import 'package:taha_boutique/features/inventory/utils/print_helper.dart';
import 'package:taha_boutique/features/settings/domain/models/print_settings.dart';
import 'package:taha_boutique/shared/utils/printer_diagnostics.dart';
import 'package:taha_boutique/shared/utils/print_service.dart';

/// يُثبت أن مسار الطباعة يجعل صفحة الجهاز = مقاس الملصق بالضبط،
/// وهو ما يمنع تقدّم البكرة عدّة ملصقات في كل طباعة.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const printer = 'XP-80';

  final product = Product(
    id: 'p1', name: 'حجاب حرير', barcode: '6130123456789',
    purchasePrice: 600, sellPrice: 1200, quantity: 10, minQuantity: 1,
  );

  test('device page becomes exactly one label', () async {
    final original = PrinterDiagnostics.probe(printer, widthMm: 40, heightMm: 20);
    print('BEFORE device page: ${original.defaultWidthMm.toStringAsFixed(1)} x '
        '${original.defaultHeightMm.toStringAsFixed(1)} mm');

    const settings = PrintSettings(ticketWidthMm: 40, ticketHeightMm: 20);
    final doc = await PrintHelper.buildBarcodeTicket(product, settings: settings);
    print('PDF page         : ${PrintService.ptToMm(doc.format.width).toStringAsFixed(1)} x '
        '${PrintService.ptToMm(doc.format.height).toStringAsFixed(1)} mm');

    // نفس ما يفعله printPdf قبل الإرسال
    final err = PrinterDiagnostics.applyPaperSize(printer, widthMm: 40, heightMm: 20);
    final after = PrinterDiagnostics.probe(printer, widthMm: 40, heightMm: 20);
    print('apply error      : ${err ?? "none"}');
    print('AFTER device page: ${after.defaultWidthMm.toStringAsFixed(1)} x '
        '${after.defaultHeightMm.toStringAsFixed(1)} mm');

    final labelsPerPage = after.defaultHeightMm / 20;
    print('labels fed/print : ${labelsPerPage.toStringAsFixed(2)}');

    expect(after.defaultWidthMm, closeTo(40, 0.6));
    expect(after.defaultHeightMm, closeTo(20, 0.6));

    // إرجاع الطابعة كما كانت
    PrinterDiagnostics.applyPaperSize(printer,
        widthMm: original.defaultWidthMm, heightMm: original.defaultHeightMm);
    final back = PrinterDiagnostics.probe(printer, widthMm: 40, heightMm: 20);
    print('RESTORED         : ${back.defaultWidthMm.toStringAsFixed(1)} x '
        '${back.defaultHeightMm.toStringAsFixed(1)} mm');
  });
}
