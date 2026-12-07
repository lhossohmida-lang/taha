import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/inventory/domain/models/product_model.dart';
import 'package:taha_boutique/shared/utils/barcode_matcher.dart';

/// «المنتج غير موجود» رغم وجوده كان سببه المطابقة الحرفية وحدها:
/// الماسحات تُلحق محارف خفيّة، وML Kit يبدّل بين UPC-A و EAN-13.
void main() {
  Product p(
    String id,
    String barcode, {
    bool special = false,
    bool online = false,
  }) => Product(
    id: id,
    name: 'منتج $id',
    barcode: barcode,
    purchasePrice: 500,
    sellPrice: 1000,
    quantity: 5,
    minQuantity: 1,
    specialStock: special,
    onlineStock: online,
  );

  group('التنظيف', () {
    test('يزيل السطر الجديد والمسافات التي تُلحقها الماسحات', () {
      expect(BarcodeMatcher.normalize('61301234\n'), '61301234');
      expect(BarcodeMatcher.normalize(' 61301234 '), '61301234');
      expect(BarcodeMatcher.normalize('6130\t1234\r\n'), '61301234');
    });

    test('يزيل محارف الاتجاه الخفيّة', () {
      expect(BarcodeMatcher.normalize('\u200e61301234\u200f'), '61301234');
      expect(BarcodeMatcher.normalize('\uFEFF61301234'), '61301234');
    });

    test('لا يمسّ الرمز السليم', () {
      expect(BarcodeMatcher.normalize('61301234'), '61301234');
      expect(BarcodeMatcher.normalize('ABC-123'), 'ABC-123');
    });

    test('يحوّل تخطيط لوحة المفاتيح العربية/الفرنسية إلى أرقام', () {
      expect(BarcodeMatcher.normalize('&é"\'(-è_çà'), '1234567890');
      expect(BarcodeMatcher.normalize('٠١٢٣٤٥٦٧٨٩'), '0123456789');
    });
  });

  group('الصيغ المتكافئة', () {
    test('UPC-A ذو 12 رقماً = EAN-13 بصفر بادئ', () {
      expect(BarcodeMatcher.matches('012345678905', '12345678905'), isTrue);
      expect(BarcodeMatcher.matches('123456789012', '0123456789012'), isTrue);
      expect(BarcodeMatcher.matches('0123456789012', '123456789012'), isTrue);
    });

    test('الأصفار البادئة لا تمنع المطابقة', () {
      expect(BarcodeMatcher.matches('00061301234', '61301234'), isTrue);
      expect(BarcodeMatcher.matches('61301234', '0061301234'), isTrue);
    });

    test('رمزان مختلفان لا يتطابقان', () {
      expect(BarcodeMatcher.matches('61301234', '61301235'), isFalse);
      expect(BarcodeMatcher.matches('61301234', '6130123'), isFalse);
      expect(BarcodeMatcher.matches('', '61301234'), isFalse);
    });
  });

  group('البحث في المخزون', () {
    final products = [
      p('a', '61301234'),
      p('b', '99887766'),
      p('c', '123456789012'),
      p('special', '55554444', special: true),
      p('online', '77778888', online: true),
    ];

    test('يجد المنتج بالمطابقة التامة', () {
      expect(BarcodeMatcher.find(products, '61301234')?.id, 'a');
    });

    test('يجده رغم السطر الجديد الملحق', () {
      expect(BarcodeMatcher.find(products, '61301234\n')?.id, 'a');
    });

    test('يجده بصيغة EAN-13 المكافئة', () {
      expect(BarcodeMatcher.find(products, '0123456789012')?.id, 'c');
    });

    test('يجد منتجات المخزون الخاص والإلكتروني', () {
      // الملصق على القطعة لا يعرف في أي قسم وضعها صاحب المحل.
      expect(BarcodeMatcher.find(products, '55554444')?.id, 'special');
      expect(BarcodeMatcher.find(products, '77778888')?.id, 'online');
    });

    test('يُفضّل المطابق التام على المتكافئ', () {
      final list = [p('loose', '0061301234'), p('exact', '61301234')];
      expect(BarcodeMatcher.find(list, '61301234')?.id, 'exact');
    });

    test('يرجع null لرمز غير موجود', () {
      expect(BarcodeMatcher.find(products, '00000000'), isNull);
      expect(BarcodeMatcher.find(products, ''), isNull);
    });

    test('يتجاهل المنتجات بلا باركود', () {
      expect(BarcodeMatcher.find([p('x', '')], '61301234'), isNull);
    });

    test('يجد مطابقة وحيدة من بداية باركود ناقص', () {
      expect(
        BarcodeMatcher.searchBarcodePrefix(products, '6130').map((p) => p.id),
        ['a'],
      );
    });

    test('لا يختار تلقائياً إذا كانت بداية الباركود مشتركة', () {
      final list = [p('a', '61301234'), p('b', '61309999')];
      expect(BarcodeMatcher.searchBarcodePrefix(list, '6130'), hasLength(2));
    });

    test('يختار بأقل عدد ممكن من الأرقام عندما تكون البداية فريدة', () {
      final list = [p('a', '61301234'), p('b', '99887766')];
      expect(
        BarcodeMatcher.findByShortestUniquePrefix(list, '61301234')?.id,
        'a',
      );
      expect(BarcodeMatcher.findByShortestUniquePrefix(list, '6130')?.id, 'a');
    });

    test('ينتظر رقماً إضافياً إذا لم تكن البداية الأولى فريدة', () {
      final list = [p('a', '61301234'), p('b', '61309999')];
      expect(
        BarcodeMatcher.findByShortestUniquePrefix(list, '61309999')?.id,
        'b',
      );
      expect(BarcodeMatcher.findByShortestUniquePrefix(list, '6130'), isNull);
    });
  });
}
