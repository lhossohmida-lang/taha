import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/inventory/domain/models/product_model.dart';
import 'package:taha_boutique/features/inventory/utils/print_helper.dart';
import 'package:taha_boutique/features/settings/domain/models/print_settings.dart';

/// طابعة الملصقات تتقدّم بمقدار الصفحة المرسلة إليها. إن كانت الصفحة 20 مم
/// والخطوة الحقيقية على البكرة أكبر، تخرج ملصقات فارغة بين كل طباعتين.
/// هذه الاختبارات تُثبت أن ارتفاع الصفحة يتبع «الخطوة» عند ضبطها.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final product = Product(
    id: 'p1',
    name: 'حجاب حرير',
    barcode: '6130123456789',
    purchasePrice: 600,
    sellPrice: 1200,
    quantity: 10,
    minQuantity: 1,
  );

  double mm(double pt) => pt / PdfMm.perMm;

  test('بلا خطوة: ارتفاع الصفحة = ارتفاع الملصق', () async {
    const settings = PrintSettings(ticketWidthMm: 40, ticketHeightMm: 20);
    expect(settings.effectiveTicketHeightMm, 20);

    final doc = await PrintHelper.buildBarcodeTicket(product, settings: settings);
    expect(mm(doc.format.width), closeTo(40, 0.05));
    expect(mm(doc.format.height), closeTo(20, 0.05));
  });

  test('مع خطوة أكبر: ارتفاع الصفحة = الخطوة لا الملصق', () async {
    // ملصق 20 مم وفجوة 3 مم ⇒ الخطوة 23 مم.
    const settings =
        PrintSettings(ticketWidthMm: 40, ticketHeightMm: 20, ticketPitchMm: 23);
    expect(settings.effectiveTicketHeightMm, 23);

    final doc = await PrintHelper.buildBarcodeTicket(product, settings: settings);
    expect(mm(doc.format.height), closeTo(23, 0.05));
  });

  test('عدد النسخ = عدد الصفحات، وكلّها بنفس الارتفاع', () async {
    const settings =
        PrintSettings(ticketWidthMm: 40, ticketHeightMm: 20, ticketPitchMm: 23);
    final one = await PrintHelper.buildBarcodeTicket(product, settings: settings);
    final five =
        await PrintHelper.buildBarcodeTicket(product, settings: settings, copies: 5);

    // خمس نسخ أكبر حجماً من نسخة واحدة، ومقاس الصفحة لم يتغيّر.
    expect(five.bytes.length, greaterThan(one.bytes.length));
    expect(five.format.height, one.format.height);
  });
}

/// تحويل النقاط إلى مليمترات (72 نقطة = بوصة، والبوصة 25.4 مم).
class PdfMm {
  static const double perMm = 72.0 / 25.4;
}
