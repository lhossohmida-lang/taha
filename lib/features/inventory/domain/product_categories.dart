/// قائمة فئات موحّدة تُستعمل في التطبيق والمتجر الإلكتروني معاً.
///
/// حقل `category` كان نصاً حرّاً، فأي قيمة قديمة تُطبَّع عبر [normalize].
class ProductCategories {
  static const String other = 'أخرى';

  static const List<String> all = [
    'حجاب',
    'خمار',
    'جلابة',
    'عباية',
    'قندورة',
    'فستان سهرة',
    'فستان فضفاض',
    'طقم صلاة',
    'إكسسوارات',
    other,
  ];

  /// مرادفات وأخطاء إملائية شائعة → الفئة الموحّدة.
  static const Map<String, String> _aliases = {
    'حجابات': 'حجاب',
    'الحجاب': 'حجاب',
    'خمر': 'خمار',
    'الخمار': 'خمار',
    'خمارات': 'خمار',
    'جلاليب': 'جلابة',
    'جلابية': 'جلابة',
    'الجلابة': 'جلابة',
    'عبايات': 'عباية',
    'العباية': 'عباية',
    'قنادر': 'قندورة',
    'القندورة': 'قندورة',
    'فساتين سهرة': 'فستان سهرة',
    'سهرة': 'فستان سهرة',
    'فساتين': 'فستان فضفاض',
    'فستان': 'فستان فضفاض',
    'صلاة': 'طقم صلاة',
    'أطقم صلاة': 'طقم صلاة',
    'اطقم صلاة': 'طقم صلاة',
    'اكسسوارات': 'إكسسوارات',
    'اكسسوار': 'إكسسوارات',
    'إكسسوار': 'إكسسوارات',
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
