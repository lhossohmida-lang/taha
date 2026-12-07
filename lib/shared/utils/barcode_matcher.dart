import '../../features/inventory/domain/models/product_model.dart';

/// مطابقة الباركود الممسوح مع منتجات المخزون.
///
/// المطابقة التامة وحدها لا تكفي، وهذا سبب رسالة «المنتج غير موجود» رغم
/// أن المنتج موجود فعلاً:
///
/// * الماسحات تُلحق أحياناً سطراً جديداً أو مسافة أو محارف تحكّم خفيّة.
/// * ML Kit يُرجع رموز UPC-A بثلاثة عشر رقماً (بصفر بادئ) بينما هي مخزَّنة
///   باثني عشر، والعكس وارد أيضاً.
/// * أصفار بادئة تُكتب أو تُحذف عند الإدخال اليدوي.
///
/// لذلك نطابق على **صيغ متكافئة** لا على النصّ الحرفي وحده.
class BarcodeMatcher {
  /// يزيل الفراغات ومحارف التحكّم غير المطبوعة.
  static String normalize(String raw) {
    const layoutDigits = <String, String>{
      '&': '1',
      'é': '2',
      '"': '3',
      "'": '4',
      '(': '5',
      '-': '6',
      'è': '7',
      '_': '8',
      'ç': '9',
      'à': '0',
    };
    // Only translate the French/Arabic number-row symbols when the whole
    // input looks numeric. A real Code-39 value such as ABC-123 must keep
    // its hyphen.
    final shouldConvertLayout =
        raw.runes.any(
          (rune) => layoutDigits.containsKey(String.fromCharCode(rune)),
        ) &&
        raw.runes.every((rune) {
          final ch = String.fromCharCode(rune);
          return layoutDigits.containsKey(ch) ||
              (rune >= 0x30 && rune <= 0x39) ||
              (rune >= 0x0660 && rune <= 0x0669) ||
              (rune >= 0x06F0 && rune <= 0x06F9) ||
              ch.trim().isEmpty ||
              rune < 0x20 ||
              rune == 0x7F;
        });

    final buffer = StringBuffer();
    for (final rune in raw.runes) {
      // نتجاهل محارف التحكّم (< 0x20) و DEL ومحارف الاتجاه الخفيّة.
      if (rune < 0x20 || rune == 0x7F) continue;
      if (rune >= 0x200B && rune <= 0x200F) continue;
      if (rune == 0xFEFF) continue;
      var ch = String.fromCharCode(rune);
      // USB barcode scanners send the physical key value. With an Arabic or
      // French AZERTY layout, the number row can therefore arrive as
      // `&é"'(-è_çà` instead of `1234567890`. Barcodes are numeric data, so
      // always convert those layout characters back to their digits.
      if (shouldConvertLayout) ch = layoutDigits[ch] ?? ch;
      if (rune >= 0x0660 && rune <= 0x0669) {
        ch = String.fromCharCode(rune - 0x0660 + 0x30);
      } else if (rune >= 0x06F0 && rune <= 0x06F9) {
        ch = String.fromCharCode(rune - 0x06F0 + 0x30);
      }
      if (ch.trim().isEmpty) continue;
      buffer.write(ch);
    }
    return buffer.toString();
  }

  static bool _isDigits(String s) =>
      s.isNotEmpty && RegExp(r'^\d+$').hasMatch(s);

  /// الصيغ المتكافئة لرمز واحد — كلّها تُعتبر نفس المنتج.
  static Set<String> variants(String raw) {
    final code = normalize(raw);
    if (code.isEmpty) return const {};

    final out = <String>{code, code.toLowerCase(), code.toUpperCase()};

    if (_isDigits(code)) {
      // بلا أصفار بادئة
      final stripped = code.replaceFirst(RegExp(r'^0+'), '');
      if (stripped.isNotEmpty) out.add(stripped);

      // UPC-A (12 رقماً) ⇄ EAN-13 (13 رقماً بصفر بادئ)
      if (code.length == 12) out.add('0$code');
      if (code.length == 13 && code.startsWith('0')) {
        out.add(code.substring(1));
      }

      // EAN-8 مخزَّن أحياناً بلا صفره البادئ
      if (code.length == 8) out.add('0$code');
    }

    out.removeWhere((e) => e.isEmpty);
    return out;
  }

  /// هل يطابق هذا الرمز باركود المنتج؟
  static bool matches(String scanned, String stored) {
    final a = variants(scanned);
    if (a.isEmpty) return false;
    final b = variants(stored);
    if (b.isEmpty) return false;
    return a.intersection(b).isNotEmpty;
  }

  /// يبحث عن المنتج داخل قائمة محمّلة — بلا أي طلب شبكة، فالنتيجة فورية.
  ///
  /// يُفضَّل المطابق التام أولاً، ثم المتكافئ، حتى لا يُختار منتج آخر حين
  /// يوجد مطابق حرفي.
  static Product? find(Iterable<Product> products, String scanned) {
    final code = normalize(scanned);
    if (code.isEmpty) return null;

    Product? loose;
    for (final p in products) {
      final stored = normalize(p.barcode);
      if (stored.isEmpty) continue;
      if (stored == code) return p;
      loose ??= matches(code, stored) ? p : null;
    }
    return loose;
  }

  /// بحث بالاسم أو بجزء من الباركود — للكتابة اليدوية لا للمسح.
  static List<Product> search(Iterable<Product> products, String query) {
    final q = normalize(query).toLowerCase();
    if (q.isEmpty) return const [];
    return products
        .where(
          (p) =>
              p.name.toLowerCase().contains(q) ||
              p.barcode.toLowerCase().contains(q),
        )
        .toList();
  }

  /// Finds products whose barcode starts with a partially read code.
  ///
  /// A label cut off at the edge can still yield the first few digits. Only
  /// the barcode is considered here (never the product name), so a unique
  /// prefix can safely be added to the cart automatically.
  static List<Product> searchBarcodePrefix(
    Iterable<Product> products,
    String query,
  ) {
    final prefix = normalize(query).toLowerCase();
    if (prefix.isEmpty) return const [];
    return products
        .where(
          (p) => variants(
            p.barcode,
          ).any((variant) => variant.toLowerCase().startsWith(prefix)),
        )
        .toList();
  }

  /// يختار المنتج بأقصر جزء متتالٍ من بداية الباركود.
  ///
  /// يبدأ برقم واحد، ثم رقمين، ثم ثلاثة... ويتوقف عند أول طول لا يطابق
  /// إلا منتجاً واحداً. إذا كانت البداية مشتركة بين منتجين فلا يختار
  /// عشوائياً، بل ينتظر قراءة أرقام إضافية. هذا مناسب للباركود الذي تقرأ
  /// منه الكاميرا جزءاً فقط بسبب وجوده على حافة التيكت.
  static Product? findByShortestUniquePrefix(
    Iterable<Product> products,
    String scanned,
  ) {
    final code = normalize(scanned).toLowerCase();
    if (code.isEmpty) return null;

    final entries = products
        .map(
          (product) => (
            product: product,
            variants: variants(
              product.barcode,
            ).map((value) => value.toLowerCase()).toSet(),
          ),
        )
        .where((entry) => entry.variants.isNotEmpty)
        .toList();

    // Do not accept a camera false-positive that is not the beginning of
    // any barcode in this store.
    final fullCandidates = entries
        .where((entry) => entry.variants.any((value) => value.startsWith(code)))
        .map((entry) => entry.product)
        .toSet()
        .toList();
    if (fullCandidates.isEmpty) return null;

    for (var length = 1; length <= code.length; length++) {
      final prefix = code.substring(0, length);
      final matches = entries
          .where(
            (entry) => entry.variants.any((value) => value.startsWith(prefix)),
          )
          .map((entry) => entry.product)
          .toSet();
      if (matches.length == 1) return matches.first;
    }
    return null;
  }
}
