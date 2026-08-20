import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/inventory/utils/print_helper.dart';

/// الملصق يُطبع على طابعة حرارية 203 نقطة/بوصة. إن كان عرض وحدة الباركود
/// (أرفع خط) كسراً من النقطة، يقرّب المحرّك بعض الخطوط لأعلى وبعضها لأسفل
/// فتتفاوت السماكات ولا يقرأ الهاتف الرمز. هذه الاختبارات تحرس ذلك.
void main() {
  const dpi = 203.0;
  double mm(double pt) => pt * 25.4 / 72;

  test('عرض الباركود مضاعف صحيح لنقطة الطابعة', () {
    const dotMm = 25.4 / dpi;
    for (final code in ['61301234', '6130123456', '613012345678', '6130123456789']) {
      final modules = PrintHelper.moduleCount(code);
      final widthMm = mm(PrintHelper.snappedBarcodeWidthPt(
          data: code, labelWidthMm: 40, dpi: dpi));
      final dotsPerModule = widthMm / modules / dotMm;

      // يجب أن يكون عدداً صحيحاً — هذا جوهر القراءة الصحيحة.
      expect(dotsPerModule, closeTo(dotsPerModule.roundToDouble(), 0.001),
          reason: 'وحدة كسرية للرمز $code');
      expect(dotsPerModule, greaterThanOrEqualTo(2.0),
          reason: 'الرمز $code رفيع جداً على ملصق 40 مم');
    }
  });

  test('الباركود مع منطقته الصامتة يبقى داخل الملصق', () {
    for (final code in ['61301234', '6130123456789']) {
      for (final labelW in [40.0, 50.0, 60.0]) {
        final widthMm = mm(PrintHelper.snappedBarcodeWidthPt(
            data: code, labelWidthMm: labelW, dpi: dpi));
        final quiet = (labelW - widthMm) / 2;
        final moduleMm = widthMm / PrintHelper.moduleCount(code);

        expect(widthMm, lessThan(labelW), reason: 'يتجاوز الملصق: $code @$labelW');
        // معيار Code128: منطقة صامتة ≥ 10 وحدات كل جانب.
        expect(quiet, greaterThanOrEqualTo(10 * moduleMm - 0.01),
            reason: 'منطقة صامتة قصيرة: $code @$labelW');
      }
    }
  });

  test('13 رقماً على ملصق 40 مم صار مقروءاً', () {
    // هذه هي الحالة التي كانت تفشل: طول فردي يجعل Code128 يبدّل المجموعة.
    expect(PrintHelper.isReadable(data: '6130123456789', labelWidthMm: 40, dpi: dpi),
        isTrue);
  });

  test('الرقم القصير أسمك من الطويل — لذلك يُقرأ من أبعد', () {
    double moduleMm(String code) =>
        mm(PrintHelper.snappedBarcodeWidthPt(
            data: code, labelWidthMm: 40, dpi: dpi)) /
        PrintHelper.moduleCount(code);

    expect(moduleMm('61301234'), greaterThan(moduleMm('6130123456789')));
  });

  test('رمز طويل جداً على ملصق ضيّق يُعلَن غير مقروء', () {
    expect(PrintHelper.isReadable(data: '1234567890123456789012', labelWidthMm: 25, dpi: dpi),
        isFalse);
  });
}
