@TestOn('windows')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/shared/utils/printer_diagnostics.dart';

void main() {
  test('probe XP-80', () {
    final r = PrinterDiagnostics.probe('XP-80', widthMm: 40, heightMm: 20);
    print('error       : ${r.error}');
    print('dpi         : ${r.dpiX} x ${r.dpiY}');
    print('driver form : ${r.defaultWidthMm.toStringAsFixed(1)} x ${r.defaultHeightMm.toStringAsFixed(1)} mm');
    print('requested   : ${r.requestedWidthMm} x ${r.requestedHeightMm} mm');
    print('applied     : ${r.appliedWidthMm.toStringAsFixed(1)} x ${r.appliedHeightMm.toStringAsFixed(1)} mm');
    print('accepted    : ${r.accepted}');
    print('wasted      : ${r.wastedLabels.toStringAsFixed(2)} labels/print');
  });
}
