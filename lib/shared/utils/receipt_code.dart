import 'barcode_matcher.dart';

/// باركود آخر الوصل: «9900» ثم أول 8 خانات من معرّف الفاتورة رقماً عشرياً.
///
/// أرقام فقط عمداً: القارئ السلكي «لوحة مفاتيح»، والحروف تتشوّه مع لوحة
/// عربية أو فرنسية.
class ReceiptCode {
  static const prefix = '9900';
  static final _pattern = RegExp('^$prefix(\\d{10})\$');

  static String? encode(String saleId) {
    final hex = saleId.replaceAll('-', '');
    if (hex.length < 8) return null;
    final value = int.tryParse(hex.substring(0, 8), radix: 16);
    if (value == null || value < 0) return null;
    return '$prefix${value.toString().padLeft(10, '0')}';
  }

  /// أول 8 خانات من معرّف الفاتورة، أو null إن لم يكن باركود وصل.
  static String? decode(String raw) {
    final match = _pattern.firstMatch(BarcodeMatcher.normalize(raw));
    if (match == null) return null;
    final value = int.parse(match.group(1)!);
    if (value > 0xFFFFFFFF) return null;
    return value.toRadixString(16).padLeft(8, '0');
  }
}
