import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/auth/domain/models/user_model.dart';
import 'package:taha_boutique/features/inventory/domain/models/product_model.dart';
import 'package:taha_boutique/features/sales/domain/models/sale_model.dart';
import 'package:taha_boutique/features/settings/domain/models/print_settings.dart';
import 'package:taha_boutique/shared/services/badge_scan.dart';
import 'package:taha_boutique/shared/services/receipt_lookup.dart';
import 'package:taha_boutique/shared/services/receipt_open.dart';
import 'package:taha_boutique/shared/utils/receipt_code.dart';
import 'package:taha_boutique/shared/utils/receipt_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const id = 'a1b2c3d4-9f00-4000-8000-000000000000';

  test('الباركود أرقام فقط ويعود إلى بداية معرّف الفاتورة', () {
    final code = ReceiptCode.encode(id)!;
    expect(code, matches(RegExp(r'^9900\d{10}$')));
    expect(ReceiptCode.decode(code), 'a1b2c3d4');
    // أصغر وأكبر قيمة.
    expect(ReceiptCode.decode(ReceiptCode.encode('00000001ff')!), '00000001');
    expect(ReceiptCode.decode(ReceiptCode.encode('ffffffffff')!), 'ffffffff');
    expect(ReceiptCode.encode('preview'), isNull);
  });

  test('لوحة فرنسية أو أرقام عربية', () {
    final code = ReceiptCode.encode(id)!;
    const azerty = ['à', '&', 'é', '"', "'", '(', '-', 'è', '_', 'ç'];
    final typed = code.split('').map((d) => azerty[int.parse(d)]).join();
    expect(ReceiptCode.decode(typed), 'a1b2c3d4');
    final arabic = code
        .split('')
        .map((d) => String.fromCharCode(0x0660 + int.parse(d)))
        .join();
    expect(ReceiptCode.decode(arabic), 'a1b2c3d4');
  });

  test('باركود المنتج والبطاقة ليس وصلاً', () {
    for (final other in ['61301234', '99123456', '9900123456789', '']) {
      expect(ReceiptCode.decode(other), isNull, reason: other);
    }
    expect(ReceiptCode.decode('99009999999999'), isNull); // أكبر من 8 خانات
  });

  test('كل نوع فاتورة إلى مكانه', () {
    expect(hitFromSale('x', {'paymentMethod': 'نقدًا'}).route, '/sales');
    expect(
        hitFromSale('x', {'paymentMethod': 'كريدي', 'creditAccountId': 'a'})
            .route,
        '/credit');
    // فاتورة كريدي قديمة بلا معرّف حساب.
    expect(hitFromSale('x', {'paymentMethod': 'كريدي'}).route, '/credit');
    expect(
        hitFromSale('x', {'paymentMethod': 'فارسمون'}).route, '/reservations');
  });

  test('العامل لا يُفتح له ما ليس له', () {
    final cashier = UserModel(
      uid: 'u',
      email: '',
      name: 'x',
      role: 'employee',
      createdAt: DateTime(2026),
      allowedScreens: const ['/sales'],
    );
    expect(canOpenRoute(cashier, '/sales'), isTrue);
    expect(canOpenRoute(cashier, '/credit'), isFalse);
  });

  testWidgets('مسح وصل من أي حقل: لا يبقى الرقم ولا يصل Enter', (tester) async {
    final opened = <String>[];
    var submitted = 0;
    final listener = BadgeScanListener(
      employees: () => const [],
      storeId: () => 'store',
      onOtherScan: (raw) {
        final prefix = ReceiptCode.decode(raw);
        if (prefix != null) opened.add(prefix);
        return prefix != null;
      },
    )..attach();
    addTearDown(listener.detach);

    final controller = TextEditingController(text: 'قبل ');
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Focus(
          onKeyEvent: (_, e) {
            if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.enter) {
              submitted++;
            }
            return KeyEventResult.ignored;
          },
          child: TextField(controller: controller, autofocus: true),
        ),
      ),
    ));
    await tester.pump();

    final code = ReceiptCode.encode(id)!;
    for (final digit in code.split('')) {
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1, character: digit);
    }
    controller.text = 'قبل $code'; // ما يكتبه القارئ في الحقل.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);

    expect(opened, ['a1b2c3d4']);
    expect(controller.text, 'قبل ');
    expect(submitted, 0);
  });

  test('الوصل يحمل الباركود، على 80 و58 مم', () async {
    Product p(String name) => Product(
        id: name,
        name: name,
        barcode: '61301234',
        purchasePrice: 1,
        sellPrice: 2,
        quantity: 1,
        minQuantity: 1);
    final sale = Sale(
      id: id,
      items: [SaleItem(product: p('فستان سهرة'), quantity: 1, unitPrice: 4500)],
      totalAmount: 4500,
      discount: 0,
      tax: 0,
      paymentMethod: 'نقدًا',
      timestamp: DateTime(2026, 8, 2, 14, 35),
      cashierId: 'u1',
    );
    Directory('build').createSync(recursive: true);
    for (final width in [80.0, 58.0]) {
      final doc = await ReceiptService.buildReceipt(sale,
          settings: PrintSettings(receiptWidthMm: width));
      File('build/receipt_code_${width.toInt()}.pdf')
          .writeAsBytesSync(doc.bytes);
    }
    File('build/receipt_code.txt').writeAsStringSync(ReceiptCode.encode(id)!);
  });
}
