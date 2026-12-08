import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:taha_boutique/features/inventory/domain/models/product_model.dart';
import 'package:taha_boutique/features/inventory/utils/print_helper.dart';
import 'package:taha_boutique/features/sales/domain/models/sale_model.dart';
import 'package:taha_boutique/features/settings/domain/models/print_design.dart';
import 'package:taha_boutique/features/settings/domain/models/print_settings.dart';
import 'package:taha_boutique/features/settings/utils/logo_image.dart';
import 'package:taha_boutique/shared/utils/pdf_fonts.dart';
import 'package:taha_boutique/shared/utils/receipt_service.dart';

final _product = Product(
  id: 'p1',
  name: 'عباية سوداء مطرّزة',
  barcode: '6130123456789',
  purchasePrice: 2000,
  sellPrice: 4500,
  quantity: 5,
  minQuantity: 1,
  category: 'عبايات',
);

Sale _sale({String? customer, bool vip = false}) => Sale(
      id: 'a1b2c3d4-0000-0000-0000-000000000000',
      items: [SaleItem(product: _product, quantity: 2, unitPrice: 4500)],
      totalAmount: 9000,
      discount: 0,
      tax: 0,
      paymentMethod: 'نقدًا',
      timestamp: DateTime(2026, 12, 8, 10, 30),
      cashierId: 'u1',
      customerName: customer,
      customerIsVip: vip,
    );

/// شعار تجريبي: مستطيل داكن بإطار، PNG.
String _logo([int w = 300, int h = 120]) {
  final image = img.Image(width: w, height: h);
  img.fill(image, color: img.ColorRgb8(255, 255, 255));
  img.fillRect(image,
      x1: 10, y1: 10, x2: w - 10, y2: h - 10, color: img.ColorRgb8(30, 30, 30));
  return base64Encode(img.encodePng(image));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const settings = PrintSettings();

  test('المتغيّرات تُملأ، وسطر المعلومة الفارغة يُحذف كله', () {
    const t = 'الفاتورة: [رقم الفاتورة]\nالزبون: [ الزبون ]\n[زبون مميز]\n[مجهول] يبقى (د.ج)';
    expect(
      fillTemplate(t, {
        ReceiptField.invoice: 'A1',
        ReceiptField.customer: '',
        ReceiptField.vip: '',
      }),
      'الفاتورة: A1\n[مجهول] يبقى (د.ج)',
    );
    expect(fillTemplate('[الزبون]', {ReceiptField.customer: ''}), '');
    expect(fillTemplate('[الزبون]', {ReceiptField.customer: 'أمينة'}), 'أمينة');
  });

  test('العنصر التالف يُصلَح أو يُترك، والقيم تُحصر', () {
    expect(DesignItem.fromMap({'type': 'video'}), isNull);
    expect(DesignItem.fromMap('x'), isNull);
    final item = DesignItem.fromMap(
        {'type': 'text', 'x': 7, 'y': -2, 'fontPt': 900, 'align': '?'})!;
    expect(item.x, 1);
    expect(item.y, 0);
    expect(item.fontPt, DesignItem.maxFont);
    expect(item.align, DesignAlign.center);
    expect(item.id, isNotEmpty);
  });

  test('التصميم يُحفظ ويُقرأ كما هو، والشعار الضخم يُرفض', () {
    final design = PrintDesign(
      logo: _logo(),
      receipt: const ReceiptDesign(enabled: true),
      ticket: TicketDesign.classic(settings).copyWith(enabled: true),
    );
    final back = PrintDesign.fromJson(design.toJson());
    expect(back.receipt.enabled, isTrue);
    expect(back.receipt.header.items.length, 3);
    expect(back.receipt.header.heightMm, 44);
    expect(back.ticket.items.map((i) => i.id),
        design.ticket.items.map((i) => i.id));
    expect(back.logoBytes, isNotNull);

    final huge = PrintDesign.fromMap(
        {'logo': 'A' * (PrintDesign.maxLogoChars + 1)});
    expect(huge.logo, isEmpty);
    // بيانات قديمة أو فارغة = الشكل الأصلي.
    expect(PrintDesign.fromMap(null).receipt.enabled, isFalse);
    expect(PrintDesign.fromJson('not json').ticket.enabled, isFalse);
  });

  test('التيكت فيه باركود دائماً حتى لو حُذف من البيانات', () {
    const t = TicketDesign(items: [DesignItem(id: 'a', text: 'x')]);
    expect(t.withBarcode.where((i) => i.type == DesignItemType.barcode),
        hasLength(1));
  });

  test('الشعار يُصغَّر إلى 600 نقطة ويبقى PNG صالحاً', () {
    final big = base64Decode(_logo(2400, 900));
    final out = prepareLogo(big)!;
    final decoded = img.decodePng(base64Decode(out))!;
    expect(decoded.width, 600);
    expect(decoded.height, 225);
    expect(prepareLogo(utf8.encode('ليست صورة')), isNull);
  });

  group('الطباعة بالتصميم', () {
    final custom = PrintDesign(
      logo: _logo(),
      receipt: ReceiptDesign(
        enabled: true,
        header: ReceiptDesign.classicHeader.copyWith(items: [
          const DesignItem(
              id: 'logo', type: DesignItemType.logo, x: 0.5, y: 0, size: 0.4),
          ...ReceiptDesign.classicHeader.items.map((i) =>
              i.id == 'store' ? i.copyWith(y: 0.3) : i),
        ]),
        footer: const DesignZone(heightMm: 14, items: [
          DesignItem(
              id: 'f', text: 'واتساب: 0550 00 00 00', x: 0, y: 1, fontPt: 8),
        ]),
      ),
      ticket: TicketDesign.classic(settings).copyWith(enabled: true, items: [
        ...TicketDesign.classic(settings).items,
        const DesignItem(
            id: 'tlogo', type: DesignItemType.logo, x: 0, y: 0, size: 0.22),
      ]),
    );

    test('الوصل: الرأس والتذييل بارتفاعهما، والمنتجات بينهما', () async {
      final classic =
          await ReceiptService.buildReceipt(_sale(), settings: settings);
      final designed = await ReceiptService.buildReceipt(_sale(),
          settings: settings, design: custom);
      final off = await ReceiptService.buildReceipt(_sale(),
          settings: settings,
          design: custom.copyWith(
              receipt: custom.receipt.copyWith(enabled: false)));

      expect(designed.widthMm, closeTo(settings.receiptWidthMm, 0.1));
      expect(designed.format.height.isFinite, isTrue);
      // تصميم غير مفعّل = الوصل القديم بالضبط.
      expect(off.heightMm, closeTo(classic.heightMm, 0.01));
      // الرأس 44 والتذييل 14 مم ثابتان، فالطول يتغيّر بفرقهما.
      expect(designed.heightMm, isNot(closeTo(classic.heightMm, 0.5)));

      final hidden = await ReceiptService.buildReceipt(_sale(),
          settings: settings,
          design: custom.copyWith(
              receipt: custom.receipt.copyWith(
                  footer: custom.receipt.footer.copyWith(heightMm: 0))));
      expect(designed.heightMm - hidden.heightMm, closeTo(14 + 3 * 25.4 / 72, 0.2));

      Directory('build').createSync(recursive: true);
      File('build/design_receipt.pdf').writeAsBytesSync(designed.bytes);
      File('build/design_receipt_vip.pdf').writeAsBytesSync(
          (await ReceiptService.buildReceipt(_sale(customer: 'أمينة', vip: true),
                  settings: settings, design: custom))
              .bytes);
    });

    test('كل خط يُطبع به الوصل والتيكت، والمجهول يرجع إلى أميري', () async {
      for (final font in [...PrintFont.all.map((f) => f.id), 'غير موجود']) {
        final design = custom.copyWith(
          receipt: custom.receipt.copyWith(font: font),
          ticket: custom.ticket.copyWith(font: font),
        );
        final receipt = await ReceiptService.buildReceipt(_sale(customer: 'أمينة'),
            settings: settings, design: design);
        final ticket = await PrintHelper.buildBarcodeTicket(_product,
            settings: settings, design: design);
        expect(receipt.bytes.length, greaterThan(1000));
        expect(ticket.bytes.length, greaterThan(1000));
        File('build/design_receipt_$font.pdf').writeAsBytesSync(receipt.bytes);
      }
      // خط لكتابة واحدة يختلف عن خط التصميم.
      final mixed = custom.copyWith(
        receipt: custom.receipt.copyWith(
          font: 'tajawal',
          header: custom.receipt.header.copyWith(items: [
            for (final i in custom.receipt.header.items)
              i.id == 'store' ? i.copyWith(font: 'lalezar') : i,
          ]),
        ),
      );
      final back = PrintDesign.fromJson(mixed.toJson());
      expect(back.receipt.font, 'tajawal');
      expect(back.receipt.header.items.firstWhere((i) => i.id == 'store').font,
          'lalezar');
      File('build/design_receipt_mixed.pdf').writeAsBytesSync(
          (await ReceiptService.buildReceipt(_sale(customer: 'أمينة', vip: true),
                  settings: settings, design: mixed))
              .bytes);
    });

    test('التيكت: نفس مقاس الملصق بالتصميم', () async {
      final doc = await PrintHelper.buildBarcodeTicket(_product,
          settings: settings, design: custom, copies: 2);
      expect(doc.widthMm, closeTo(settings.ticketWidthMm, 0.1));
      expect(doc.heightMm, closeTo(settings.effectiveTicketHeightMm, 0.1));
      File('build/design_ticket.pdf').writeAsBytesSync(doc.bytes);
    });
  });
}
