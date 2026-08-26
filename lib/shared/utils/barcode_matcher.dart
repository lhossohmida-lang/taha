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
    final buffer = StringBuffer();
    for (final rune in raw.runes) {
      // نتجاهل محارف التحكّم (< 0x20) و DEL ومحارف الاتجاه الخفيّة.
      if (rune < 0x20 || rune == 0x7F) continue;
      if (rune >= 0x200B && rune <= 0x200F) continue;
      if (rune == 0xFEFF) continue;
      final ch = String.fromCharCode(rune);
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
        .where((p) =>
            p.name.toLowerCase().contains(q) ||
            p.barcode.toLowerCase().contains(q))
        .toList();
  }
}
