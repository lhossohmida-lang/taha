@TestOn('windows')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/shared/utils/printer_diagnostics.dart';

void main() {
  test('apply then restore paper size on XP-80', () {
    final before = PrinterDiagnostics.probe('XP-80', widthMm: 40, heightMm: 20);
    print('BEFORE driver form: ${before.defaultWidthMm.toStringAsFixed(1)} x ${before.defaultHeightMm.toStringAsFixed(1)} mm');

    final err = PrinterDiagnostics.applyPaperSize('XP-80', widthMm: 40, heightMm: 20);
    print('APPLY result: ${err ?? "ok"}');

    final after = PrinterDiagnostics.probe('XP-80', widthMm: 40, heightMm: 20);
    print('AFTER  driver form: ${after.defaultWidthMm.toStringAsFixed(1)} x ${after.defaultHeightMm.toStringAsFixed(1)} mm');

    // نُعيد الطابعة إلى ورق الوصولات حتى لا نُفسد إعدادات الجهاز.
    final restore = PrinterDiagnostics.applyPaperSize('XP-80',
        widthMm: before.defaultWidthMm, heightMm: before.defaultHeightMm);
    print('RESTORE result: ${restore ?? "ok"}');
    final back = PrinterDiagnostics.probe('XP-80', widthMm: 40, heightMm: 20);
    print('BACK   driver form: ${back.defaultWidthMm.toStringAsFixed(1)} x ${back.defaultHeightMm.toStringAsFixed(1)} mm');
  });
}
