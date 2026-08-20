import 'dart:convert';

/// إعدادات الطباعة — تُحفظ محلياً لأن الطابعات تختلف من جهاز لآخر.
///
/// كل المقاسات بالمليمتر. التطبيق يفرض هذه المقاسات على الدرايفر مباشرة
/// (DEVMODE على ويندوز) بدل الاعتماد على إعداداته، فلا حاجة لتغيير الورق
/// من لوحة تحكّم ويندوز في كل مرة.
class PrintSettings {
  // ── وصل نقطة البيع والتقارير (ورق لفّة، طول غير مقصوص) ──
  final double receiptWidthMm;
  final double receiptMarginLeftMm;
  final double receiptMarginRightMm;
  final double receiptMarginTopMm;

  /// مسافة تغذية بعد نهاية الوصل ليخرج من فوق رأس الطباعة قبل القطع.
  final double receiptFeedMm;

  /// معامل تكبير خطوط الوصل (1.0 = الحجم الافتراضي).
  final double receiptFontScale;

  /// اسم طابعة الوصولات. فارغ = الطابعة الافتراضية للنظام.
  final String receiptPrinter;

  // ── تيكت الباركود في المخزون (ملصق مقصوص) ──
  final double ticketWidthMm;
  final double ticketHeightMm;
  final double ticketMarginMm;

  /// ارتفاع أعمدة الباركود نفسها (بلا الأرقام).
  final double ticketBarcodeHeightMm;
  final double ticketNameFontPt;
  final double ticketPriceFontPt;
  final double ticketCodeFontPt;
  final bool ticketShowStoreName;
  final bool ticketShowPrice;

  /// اسم طابعة الملصقات. فارغ = نفس طابعة الوصولات.
  final String ticketPrinter;

  /// إزاحة أفقية ورأسية للمحتوى داخل الملصق (مم، تقبل السالب).
  /// تُستعمل لمعايرة طابعات الملصقات التي لا تبدأ الطباعة من حافّة الملصق.
  final double ticketOffsetXMm;
  final double ticketOffsetYMm;

  /// يطبع إطاراً حول حدود الملصق — للمعايرة فقط، أطفئه بعد الضبط.
  final bool ticketShowFrame;

  /// الخطوة: المسافة من بداية ملصق إلى بداية الملصق التالي (الملصق + الفجوة).
  ///
  /// هذه أهم قيمة في طابعات الملصقات. إن كانت صفحتنا أقصر من الخطوة الحقيقية
  /// تُهدر ملصقات فارغة بين كل طباعتين، وإن كانت أطول يتوزّع المحتوى على
  /// ملصقين. صفر = استعمل ارتفاع الملصق نفسه.
  final double ticketPitchMm;

  /// دقّة طابعة الملصقات (نقطة/بوصة). طابعات الملصقات الحرارية 203 غالباً.
  ///
  /// تُستعمل لتقريب عرض وحدة الباركود إلى عدد صحيح من نقاط الطابعة، وهو
  /// شرط قراءته: الوحدة الكسرية تجعل الخطوط متفاوتة السماكة.
  final double ticketDpi;

  // ── ملصق طلبية المتجر الإلكتروني (ملصق شحن كبير) ──
  final double orderLabelWidthMm;
  final double orderLabelHeightMm;
  final double orderLabelMarginMm;
  final double orderLabelFontScale;

  /// اسم طابعة ملصقات الطلبات. فارغ = نفس طابعة الوصولات.
  final String orderLabelPrinter;

  const PrintSettings({
    this.receiptWidthMm = 82,
    this.receiptMarginLeftMm = 3,
    this.receiptMarginRightMm = 3,
    this.receiptMarginTopMm = 3,
    this.receiptFeedMm = 4,
    this.receiptFontScale = 1.0,
    this.receiptPrinter = '',
    this.ticketWidthMm = 40,
    this.ticketHeightMm = 20,
    this.ticketMarginMm = 1.2,
    this.ticketBarcodeHeightMm = 7.5,
    this.ticketNameFontPt = 6.5,
    this.ticketPriceFontPt = 6.0,
    this.ticketCodeFontPt = 5.0,
    this.ticketShowStoreName = false,
    this.ticketShowPrice = true,
    this.ticketPrinter = '',
    this.ticketOffsetXMm = 0,
    this.ticketOffsetYMm = 0,
    this.ticketShowFrame = false,
    this.ticketPitchMm = 0,
    this.ticketDpi = 203,
    this.orderLabelWidthMm = 100,
    this.orderLabelHeightMm = 150,
    this.orderLabelMarginMm = 4,
    this.orderLabelFontScale = 1.0,
    this.orderLabelPrinter = '',
  });

  static const PrintSettings defaults = PrintSettings();

  Map<String, dynamic> toMap() => {
        'receiptWidthMm': receiptWidthMm,
        'receiptMarginLeftMm': receiptMarginLeftMm,
        'receiptMarginRightMm': receiptMarginRightMm,
        'receiptMarginTopMm': receiptMarginTopMm,
        'receiptFeedMm': receiptFeedMm,
        'receiptFontScale': receiptFontScale,
        'receiptPrinter': receiptPrinter,
        'ticketWidthMm': ticketWidthMm,
        'ticketHeightMm': ticketHeightMm,
        'ticketMarginMm': ticketMarginMm,
        'ticketBarcodeHeightMm': ticketBarcodeHeightMm,
        'ticketNameFontPt': ticketNameFontPt,
        'ticketPriceFontPt': ticketPriceFontPt,
        'ticketCodeFontPt': ticketCodeFontPt,
        'ticketShowStoreName': ticketShowStoreName,
        'ticketShowPrice': ticketShowPrice,
        'ticketPrinter': ticketPrinter,
        'ticketOffsetXMm': ticketOffsetXMm,
        'ticketOffsetYMm': ticketOffsetYMm,
        'ticketShowFrame': ticketShowFrame,
        'ticketPitchMm': ticketPitchMm,
        'ticketDpi': ticketDpi,
        'orderLabelWidthMm': orderLabelWidthMm,
        'orderLabelHeightMm': orderLabelHeightMm,
        'orderLabelMarginMm': orderLabelMarginMm,
        'orderLabelFontScale': orderLabelFontScale,
        'orderLabelPrinter': orderLabelPrinter,
      };

  static double _d(Map<String, dynamic> m, String k, double fallback) {
    final v = m[k];
    if (v is num) return v.toDouble();
    return fallback;
  }

  factory PrintSettings.fromMap(Map<String, dynamic> m) {
    const d = PrintSettings();
    return PrintSettings(
      receiptWidthMm: _d(m, 'receiptWidthMm', d.receiptWidthMm),
      receiptMarginLeftMm: _d(m, 'receiptMarginLeftMm', d.receiptMarginLeftMm),
      receiptMarginRightMm: _d(m, 'receiptMarginRightMm', d.receiptMarginRightMm),
      receiptMarginTopMm: _d(m, 'receiptMarginTopMm', d.receiptMarginTopMm),
      receiptFeedMm: _d(m, 'receiptFeedMm', d.receiptFeedMm),
      receiptFontScale: _d(m, 'receiptFontScale', d.receiptFontScale),
      receiptPrinter: m['receiptPrinter'] ?? d.receiptPrinter,
      ticketWidthMm: _d(m, 'ticketWidthMm', d.ticketWidthMm),
      ticketHeightMm: _d(m, 'ticketHeightMm', d.ticketHeightMm),
      ticketMarginMm: _d(m, 'ticketMarginMm', d.ticketMarginMm),
      ticketBarcodeHeightMm: _d(m, 'ticketBarcodeHeightMm', d.ticketBarcodeHeightMm),
      ticketNameFontPt: _d(m, 'ticketNameFontPt', d.ticketNameFontPt),
      ticketPriceFontPt: _d(m, 'ticketPriceFontPt', d.ticketPriceFontPt),
      ticketCodeFontPt: _d(m, 'ticketCodeFontPt', d.ticketCodeFontPt),
      ticketShowStoreName: m['ticketShowStoreName'] ?? d.ticketShowStoreName,
      ticketShowPrice: m['ticketShowPrice'] ?? d.ticketShowPrice,
      ticketPrinter: m['ticketPrinter'] ?? d.ticketPrinter,
      ticketOffsetXMm: _d(m, 'ticketOffsetXMm', d.ticketOffsetXMm),
      ticketOffsetYMm: _d(m, 'ticketOffsetYMm', d.ticketOffsetYMm),
      ticketShowFrame: m['ticketShowFrame'] ?? d.ticketShowFrame,
      ticketPitchMm: _d(m, 'ticketPitchMm', d.ticketPitchMm),
      ticketDpi: _d(m, 'ticketDpi', d.ticketDpi),
      orderLabelWidthMm: _d(m, 'orderLabelWidthMm', d.orderLabelWidthMm),
      orderLabelHeightMm: _d(m, 'orderLabelHeightMm', d.orderLabelHeightMm),
      orderLabelMarginMm: _d(m, 'orderLabelMarginMm', d.orderLabelMarginMm),
      orderLabelFontScale: _d(m, 'orderLabelFontScale', d.orderLabelFontScale),
      orderLabelPrinter: m['orderLabelPrinter'] ?? d.orderLabelPrinter,
    );
  }

  String toJson() => jsonEncode(toMap());

  factory PrintSettings.fromJson(String source) {
    try {
      return PrintSettings.fromMap(
          Map<String, dynamic>.from(jsonDecode(source) as Map));
    } catch (_) {
      return const PrintSettings();
    }
  }

  PrintSettings copyWith({
    double? receiptWidthMm,
    double? receiptMarginLeftMm,
    double? receiptMarginRightMm,
    double? receiptMarginTopMm,
    double? receiptFeedMm,
    double? receiptFontScale,
    String? receiptPrinter,
    double? ticketWidthMm,
    double? ticketHeightMm,
    double? ticketMarginMm,
    double? ticketBarcodeHeightMm,
    double? ticketNameFontPt,
    double? ticketPriceFontPt,
    double? ticketCodeFontPt,
    bool? ticketShowStoreName,
    bool? ticketShowPrice,
    String? ticketPrinter,
    double? ticketOffsetXMm,
    double? ticketOffsetYMm,
    bool? ticketShowFrame,
    double? ticketPitchMm,
    double? ticketDpi,
    double? orderLabelWidthMm,
    double? orderLabelHeightMm,
    double? orderLabelMarginMm,
    double? orderLabelFontScale,
    String? orderLabelPrinter,
  }) {
    return PrintSettings(
      receiptWidthMm: receiptWidthMm ?? this.receiptWidthMm,
      receiptMarginLeftMm: receiptMarginLeftMm ?? this.receiptMarginLeftMm,
      receiptMarginRightMm: receiptMarginRightMm ?? this.receiptMarginRightMm,
      receiptMarginTopMm: receiptMarginTopMm ?? this.receiptMarginTopMm,
      receiptFeedMm: receiptFeedMm ?? this.receiptFeedMm,
      receiptFontScale: receiptFontScale ?? this.receiptFontScale,
      receiptPrinter: receiptPrinter ?? this.receiptPrinter,
      ticketWidthMm: ticketWidthMm ?? this.ticketWidthMm,
      ticketHeightMm: ticketHeightMm ?? this.ticketHeightMm,
      ticketMarginMm: ticketMarginMm ?? this.ticketMarginMm,
      ticketBarcodeHeightMm: ticketBarcodeHeightMm ?? this.ticketBarcodeHeightMm,
      ticketNameFontPt: ticketNameFontPt ?? this.ticketNameFontPt,
      ticketPriceFontPt: ticketPriceFontPt ?? this.ticketPriceFontPt,
      ticketCodeFontPt: ticketCodeFontPt ?? this.ticketCodeFontPt,
      ticketShowStoreName: ticketShowStoreName ?? this.ticketShowStoreName,
      ticketShowPrice: ticketShowPrice ?? this.ticketShowPrice,
      ticketPrinter: ticketPrinter ?? this.ticketPrinter,
      ticketOffsetXMm: ticketOffsetXMm ?? this.ticketOffsetXMm,
      ticketOffsetYMm: ticketOffsetYMm ?? this.ticketOffsetYMm,
      ticketShowFrame: ticketShowFrame ?? this.ticketShowFrame,
      ticketPitchMm: ticketPitchMm ?? this.ticketPitchMm,
      ticketDpi: ticketDpi ?? this.ticketDpi,
      orderLabelWidthMm: orderLabelWidthMm ?? this.orderLabelWidthMm,
      orderLabelHeightMm: orderLabelHeightMm ?? this.orderLabelHeightMm,
      orderLabelMarginMm: orderLabelMarginMm ?? this.orderLabelMarginMm,
      orderLabelFontScale: orderLabelFontScale ?? this.orderLabelFontScale,
      orderLabelPrinter: orderLabelPrinter ?? this.orderLabelPrinter,
    );
  }
}

/// الارتفاع الفعلي للصفحة المرسلة للطابعة: الخطوة إن ضُبطت، وإلا ارتفاع الملصق.
extension TicketPageHeight on PrintSettings {
  double get effectiveTicketHeightMm =>
      ticketPitchMm > 0 ? ticketPitchMm : ticketHeightMm;
}

/// تحويل مليمتر إلى نقاط PDF (1 بوصة = 72 نقطة = 25.4 مم).
double mmToPt(double mm) => mm * 72.0 / 25.4;

/// تحويل نقاط PDF إلى مليمتر.
double ptToMm(double pt) => pt * 25.4 / 72.0;
