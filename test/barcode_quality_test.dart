import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/inventory/utils/print_helper.dart';

/// «منتجات تُقرأ بسرعة وأخرى لا تُقرأ أبداً» — الفرق هو عدد نقاط الطابعة
/// لكل وحدة باركود. الرموز الطويلة تسقط إلى نقطتين فتصير حدّية.
void main() {
  const dpi = 203.0;

  test('الرموز القصيرة تُطبع بثلاث نقاط لكل خط', () {
    for (final code in ['613012', '61301234']) {
      expect(PrintHelper.dotsPerModule(data: code, labelWidthMm: 40, dpi: dpi), 3,
          reason: 'الرمز $code');
      expect(PrintHelper.isFastToScan(data: code, labelWidthMm: 40, dpi: dpi),
          isTrue);
    }
  });

  test('الرموز الطويلة تسقط إلى نقطتين — وهي التي لا تُقرأ', () {
    for (final code in ['6130123456', '613012345678', '6130123456789']) {
      expect(PrintHelper.dotsPerModule(data: code, labelWidthMm: 40, dpi: dpi), 2,
          reason: 'الرمز $code');
      expect(PrintHelper.isFastToScan(data: code, labelWidthMm: 40, dpi: dpi),
          isFalse);
    }
  });

  test('أقصى طول رقمي مقروء بسرعة على ملصق 40 مم هو 8', () {
    expect(PrintHelper.maxDigitsFor(labelWidthMm: 40, dpi: dpi), 8);
  });

  test('الملصق الأعرض يسمح برموز أطول', () {
    expect(PrintHelper.maxDigitsFor(labelWidthMm: 60, dpi: dpi),
        greaterThan(PrintHelper.maxDigitsFor(labelWidthMm: 40, dpi: dpi)));
  });

  test('الملصق الضيّق جداً لا يقبل شيئاً بجودة عالية', () {
    expect(PrintHelper.maxDigitsFor(labelWidthMm: 15, dpi: dpi), 0);
  });
}
