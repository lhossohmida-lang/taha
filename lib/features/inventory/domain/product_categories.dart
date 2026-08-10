/// قائمة فئات موحّدة تُستعمل في التطبيق والمتجر الإلكتروني معاً.
///
/// حقل `category` كان نصاً حرّاً، فأي قيمة قديمة تُطبَّع عبر [normalize].
class ProductCategories {
  static const String other = 'أخرى';

  static const List<String> all = [
    'حجاب',
    'روب حجاب',
    other,
  ];


  /// مرادفات وأخطاء إملائية شائعة → الفئة الموحّدة.
  static const Map<String, String> _aliases = {
    'حجابات': 'حجاب',
    'الحجاب': 'حجاب',
    'خمار': 'حجاب',
    'خمر': 'حجاب',
    'طرحة': 'حجاب',
    'اسدال': 'حجاب',
    'إسدال': 'حجاب',
    'روب': 'روب حجاب',
    'روبات': 'روب حجاب',
    'الروب': 'روب حجاب',
    'روب الحجاب': 'روب حجاب',
    'جلابة': 'روب حجاب',
    'عباية': 'روب حجاب',
  };


  /// يحوّل أي قيمة قديمة إلى فئة معتمدة. غير المعروف → [other].
  static String normalize(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return other;
    if (all.contains(value)) return value;

    final alias = _aliases[value];
    if (alias != null) return alias;

    // مطابقة جزئية: "عباية سوداء" → "عباية"
    for (final category in all) {
      if (category != other && value.contains(category)) return category;
    }
    for (final entry in _aliases.entries) {
      if (value.contains(entry.key)) return entry.value;
    }

    return other;
  }

  /// هل تحتاج هذه القيمة إلى ترحيل؟
  static bool needsMigration(String raw) => normalize(raw) != raw.trim();
}
