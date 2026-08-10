/// المقاسات والألوان المقترحة في شاشة المنتج.
class ProductOptions {
  /// مقاسات الألبسة النسائية الجزائرية — أرقام زوجية من 38 إلى 56.
  static const List<String> sizes = [
    '38', '40', '42', '44', '46', '48', '50', '52', '54', '56',
  ];

  /// مقاسات إضافية لما لا يُقاس بالأرقام (الحجاب مثلاً).
  static const List<String> extraSizes = ['مقاس واحد', 'قصير', 'طويل'];

  static List<String> get allSizes => [...sizes, ...extraSizes];

  /// قائمة ألوان شاملة مع ما يقابلها لعرض دائرة اللون في الواجهة.
  /// القيمة رقم لون بصيغة 0xAARRGGBB.
  static const Map<String, int> colors = {
    // أساسية
    'أسود': 0xFF000000,
    'أبيض': 0xFFFFFFFF,
    'رمادي': 0xFF9E9E9E,
    'رمادي فاتح': 0xFFD5D5D5,
    'رمادي غامق': 0xFF4F4F4F,
    'فضي': 0xFFC0C0C0,

    // بيج وبنّي
    'بيج': 0xFFE8D9C0,
    'كريمي': 0xFFF5EFE0,
    'عاجي': 0xFFFFFFF0,
    'بني': 0xFF795548,
    'بني فاتح': 0xFFB08968,
    'بني غامق': 0xFF4E342E,
    'جملي': 0xFFC19A6B,
    'كافيه': 0xFF6F4E37,
    'كراميل': 0xFFC68E17,
    'شامباني': 0xFFF7E7CE,
    'ذهبي': 0xFFC6A449,
    'نحاسي': 0xFFB87333,
    'برونزي': 0xFFCD7F32,

    // أزرق
    'كحلي': 0xFF1B2A49,
    'أزرق': 0xFF2196F3,
    'أزرق فاتح': 0xFF90CAF9,
    'أزرق غامق': 0xFF0D47A1,
    'سماوي': 0xFF87CEEB,
    'تركوازي': 0xFF40E0D0,
    'بترولي': 0xFF06666B,
    'نيلي': 0xFF3F51B5,

    // أخضر
    'أخضر': 0xFF4CAF50,
    'أخضر فاتح': 0xFFA5D6A7,
    'أخضر غامق': 0xFF1B5E20,
    'زيتي': 0xFF808000,
    'نعناعي': 0xFF98FF98,
    'زمردي': 0xFF50C878,
    'كاكي': 0xFF8A9A5B,

    // أحمر ووردي
    'أحمر': 0xFFE53935,
    'أحمر غامق': 0xFF8B0000,
    'خمري': 0xFF722F37,
    'بوردو': 0xFF6D071A,
    'وردي': 0xFFF48FB1,
    'وردي فاتح': 0xFFFCE4EC,
    'فوشيا': 0xFFFF00A0,
    'مرجاني': 0xFFFF7F50,
    'سلموني': 0xFFFA8072,
    'عنّابي': 0xFF9B1B30,

    // بنفسجي
    'بنفسجي': 0xFF9C27B0,
    'موف': 0xFFA2829F,
    'موف فاتح': 0xFFD1C4E9,
    'ليلكي': 0xFFC8A2C8,
    'أرجواني': 0xFF6A0DAD,

    // أصفر وبرتقالي
    'أصفر': 0xFFFDD835,
    'أصفر فاتح': 0xFFFFF9C4,
    'خردلي': 0xFFE1AD01,
    'برتقالي': 0xFFFF9800,
    'مشمشي': 0xFFFBCEB1,
    'خوخي': 0xFFFFDAB9,

    // منقّشة
    'مطرّز': 0xFFC6A449,
    'منقّط': 0xFF9E9E9E,
    'مخطّط': 0xFF607D8B,
    'متعدّد الألوان': 0xFF7E57C2,
  };

  static List<String> get colorNames => colors.keys.toList();

  /// أشهر الألوان — تُعرض أولاً كاختصار.
  static const List<String> topColors = [
    'أسود', 'أبيض', 'بيج', 'كحلي', 'بني', 'رمادي',
    'خمري', 'زيتي', 'موف', 'وردي',
  ];

  static int? colorValue(String name) => colors[name.trim()];
}
