import 'dart:convert';
import 'dart:typed_data';

import 'print_settings.dart';

/// تصميم الوصل والتيكت كما يرسمه المالك: نصوص حرّة في أي مكان وشعار.
///
/// يُحفظ في Firestore فيطبع الحاسوب نفس التصميم الذي رُسم على الهاتف.
/// المواضع نِسَب من المساحة (0..1) لا ملّيمترات، فتبقى صحيحة إن تغيّر
/// مقاس الورق: 0 = يسار/أعلى، 1 = يمين/أسفل، والعنصر لا يخرج عن المساحة.
enum DesignItemType { text, logo, barcode }

enum DesignAlign { left, center, right }

class DesignItem {
  final String id;
  final DesignItemType type;

  /// النص مع المعلومات المتغيّرة، مثل «الفاتورة: [رقم الفاتورة]».
  /// قد يكون عدّة أسطر.
  final String text;
  final double x;
  final double y;
  final double fontPt;
  final bool bold;
  final DesignAlign align;

  /// الشعار: عرضه نسبةً من عرض المساحة. الباركود: ارتفاعه نسبةً من ارتفاعها.
  final double size;

  /// خط هذه الكتابة. فارغ = خط التصميم كله.
  final String font;

  const DesignItem({
    required this.id,
    this.type = DesignItemType.text,
    this.text = '',
    this.x = 0.5,
    this.y = 0.5,
    this.fontPt = 9,
    this.bold = false,
    this.align = DesignAlign.center,
    this.size = 0.4,
    this.font = '',
  });

  static const minFont = 4.0;
  static const maxFont = 40.0;

  DesignItem copyWith({
    String? text,
    double? x,
    double? y,
    double? fontPt,
    bool? bold,
    DesignAlign? align,
    double? size,
    String? font,
  }) =>
      DesignItem(
        id: id,
        type: type,
        text: text ?? this.text,
        x: _unit(x ?? this.x),
        y: _unit(y ?? this.y),
        fontPt: (fontPt ?? this.fontPt).clamp(minFont, maxFont).toDouble(),
        bold: bold ?? this.bold,
        align: align ?? this.align,
        size: (size ?? this.size).clamp(0.05, 1).toDouble(),
        font: font ?? this.font,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'type': type.name,
        if (type == DesignItemType.text) 'text': text,
        'x': x,
        'y': y,
        if (type == DesignItemType.text) ...{
          'fontPt': fontPt,
          'bold': bold,
          'align': align.name,
          if (font.isNotEmpty) 'font': font,
        },
        if (type != DesignItemType.text) 'size': size,
      };

  /// null إن كان العنصر تالفاً أو من نوع لا نعرفه.
  static DesignItem? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final type = DesignItemType.values
        .where((t) => t.name == raw['type'])
        .firstOrNull;
    if (type == null) return null;
    double num_(Object? v, double fallback) =>
        v is num && v.isFinite ? v.toDouble() : fallback;
    return DesignItem(
      id: '${raw['id'] ?? ''}'.isEmpty ? newDesignId() : '${raw['id']}',
      type: type,
      text: raw['text'] is String ? raw['text'] as String : '',
      x: _unit(num_(raw['x'], 0.5)),
      y: _unit(num_(raw['y'], 0.5)),
      fontPt: num_(raw['fontPt'], 9).clamp(minFont, maxFont).toDouble(),
      bold: raw['bold'] == true,
      align: DesignAlign.values
              .where((a) => a.name == raw['align'])
              .firstOrNull ??
          DesignAlign.center,
      size: num_(raw['size'], 0.4).clamp(0.05, 1).toDouble(),
      font: raw['font'] is String ? raw['font'] as String : '',
    );
  }
}

double _unit(double v) => v.isFinite ? v.clamp(0, 1).toDouble() : 0.5;

int _seq = 0;

/// معرّف فريد لعنصر جديد.
String newDesignId() =>
    '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${(_seq++).toRadixString(36)}';

List<DesignItem> _items(Object? raw) => raw is List
    ? raw.map(DesignItem.fromMap).whereType<DesignItem>().toList()
    : <DesignItem>[];

/// مساحة حرّة في الوصل (الرأس أو التذييل).
class DesignZone {
  final double heightMm;
  final List<DesignItem> items;

  const DesignZone({required this.heightMm, this.items = const []});

  static const maxHeightMm = 150.0;

  DesignZone copyWith({double? heightMm, List<DesignItem>? items}) => DesignZone(
        heightMm: (heightMm ?? this.heightMm).clamp(0, maxHeightMm).toDouble(),
        items: items ?? this.items,
      );

  Map<String, dynamic> toMap() => {
        'heightMm': heightMm,
        'items': items.map((i) => i.toMap()).toList(),
      };

  static DesignZone fromMap(Object? raw, DesignZone fallback) {
    if (raw is! Map) return fallback;
    final h = raw['heightMm'];
    return DesignZone(
      heightMm: h is num && h.isFinite
          ? h.toDouble().clamp(0, maxHeightMm).toDouble()
          : fallback.heightMm,
      items: raw['items'] is List ? _items(raw['items']) : fallback.items,
    );
  }
}

/// الوصل: رأس حرّ، ثم المنتجات والمجاميع (تُملأ تلقائياً)، ثم تذييل حرّ.
class ReceiptDesign {
  final bool enabled;
  final DesignZone header;
  final DesignZone footer;

  /// خط الوصل كله (معرّف من PrintFont).
  final String font;

  const ReceiptDesign({
    this.enabled = false,
    this.header = classicHeader,
    this.footer = classicFooter,
    this.font = 'amiri',
  });

  static const info = 'رقم الفاتورة: [${ReceiptField.invoice}]\n'
      'التاريخ: [${ReceiptField.date}]\n'
      'الزبون: [${ReceiptField.customer}]\n'
      '[${ReceiptField.vip}]\n'
      'طريقة الدفع: [${ReceiptField.payment}]';

  /// نفس شكل الوصل القديم، نقطة بداية للتعديل.
  static const classicHeader = DesignZone(heightMm: 44, items: [
    DesignItem(
        id: 'store',
        text: '[${ReceiptField.store}]',
        x: 0.5,
        y: 0,
        fontPt: 13,
        bold: true),
    DesignItem(
        id: 'title', text: '[${ReceiptField.title}]', x: 0.5, y: 0.21, fontPt: 9),
    DesignItem(
        id: 'info',
        text: info,
        x: 1,
        y: 1,
        fontPt: 8.5,
        align: DesignAlign.right),
  ]);

  static const classicFooter = DesignZone(heightMm: 10, items: [
    DesignItem(
        id: 'thanks',
        text: 'شكرًا لتسوقكم معنا',
        x: 0.5,
        y: 0.5,
        fontPt: 9,
        bold: true),
  ]);

  ReceiptDesign copyWith(
          {bool? enabled, DesignZone? header, DesignZone? footer, String? font}) =>
      ReceiptDesign(
        enabled: enabled ?? this.enabled,
        header: header ?? this.header,
        footer: footer ?? this.footer,
        font: font ?? this.font,
      );

  Map<String, dynamic> toMap() => {
        'enabled': enabled,
        'header': header.toMap(),
        'footer': footer.toMap(),
        'font': font,
      };

  static ReceiptDesign fromMap(Object? raw) {
    if (raw is! Map) return const ReceiptDesign();
    return ReceiptDesign(
      enabled: raw['enabled'] == true,
      header: DesignZone.fromMap(raw['header'], classicHeader),
      footer: DesignZone.fromMap(raw['footer'], classicFooter),
      font: raw['font'] is String ? raw['font'] as String : 'amiri',
    );
  }
}

/// التيكت: كل الملصق مساحة حرّة، والباركود عنصر يُحرَّك ولا يُحذف.
class TicketDesign {
  final bool enabled;
  final List<DesignItem> items;

  /// خط التيكت كله (معرّف من PrintFont).
  final String font;

  const TicketDesign(
      {this.enabled = false, this.items = const [], this.font = 'amiri'});

  /// نقطة بداية تشبه التيكت القديم بإعدادات الطباعة الحالية.
  factory TicketDesign.classic(PrintSettings s) {
    final store = s.ticketShowStoreName;
    final price = s.ticketShowPrice;
    return TicketDesign(items: [
      if (store)
        DesignItem(
            id: 'store',
            text: '[${TicketField.store}]',
            x: 0.5,
            y: 0,
            fontPt: s.ticketCodeFontPt * 0.85),
      DesignItem(
          id: 'name',
          text: '[${TicketField.name}]',
          x: 0.5,
          y: store ? 0.16 : 0,
          fontPt: s.ticketNameFontPt,
          bold: true),
      DesignItem(
          id: 'barcode',
          type: DesignItemType.barcode,
          x: 0.5,
          y: 0.5,
          size: price ? 0.42 : 0.5),
      DesignItem(
          id: 'code',
          text: '[${TicketField.code}]',
          x: 0.5,
          y: price ? 0.82 : 1,
          fontPt: s.ticketCodeFontPt,
          bold: true),
      if (price)
        DesignItem(
            id: 'price',
            text: '[${TicketField.price}]',
            x: 0.5,
            y: 1,
            fontPt: s.ticketPriceFontPt,
            bold: true),
    ]);
  }

  /// الباركود موجود دائماً: تيكت بلا باركود لا فائدة منه.
  List<DesignItem> get withBarcode =>
      items.any((i) => i.type == DesignItemType.barcode)
          ? items
          : [
              ...items,
              const DesignItem(
                  id: 'barcode', type: DesignItemType.barcode, size: 0.45),
            ];

  TicketDesign copyWith({bool? enabled, List<DesignItem>? items, String? font}) =>
      TicketDesign(
        enabled: enabled ?? this.enabled,
        items: items ?? this.items,
        font: font ?? this.font,
      );

  Map<String, dynamic> toMap() => {
        'enabled': enabled,
        'items': items.map((i) => i.toMap()).toList(),
        'font': font,
      };

  static TicketDesign fromMap(Object? raw) {
    if (raw is! Map) return const TicketDesign();
    return TicketDesign(
      enabled: raw['enabled'] == true,
      items: _items(raw['items']),
      font: raw['font'] is String ? raw['font'] as String : 'amiri',
    );
  }
}

/// ملصق طلبية المتجر: رأس حرّ، ثم محتويات الطرد (تلقائياً)، ثم أسفل حرّ
/// فيه باركود رقم الطلبية.
class LabelDesign {
  final bool enabled;
  final DesignZone header;
  final DesignZone footer;

  /// خط الملصق كله (معرّف من PrintFont).
  final String font;

  const LabelDesign({
    this.enabled = false,
    this.header = classicHeader,
    this.footer = classicFooter,
    this.font = 'amiri',
  });

  /// يشبه الملصق الأصلي، نقطة بداية للتعديل.
  static const classicHeader = DesignZone(heightMm: 58, items: [
    DesignItem(
        id: 'store',
        text: '[${LabelField.store}]',
        x: 1,
        y: 0,
        fontPt: 11,
        bold: true,
        align: DesignAlign.right),
    DesignItem(
        id: 'date',
        text: '[${LabelField.date}]',
        x: 1,
        y: 0.12,
        fontPt: 7,
        align: DesignAlign.right),
    DesignItem(
        id: 'number',
        text: '[${LabelField.number}]\n[${LabelField.type}]',
        x: 0,
        y: 0,
        fontPt: 12,
        bold: true,
        align: DesignAlign.left),
    DesignItem(
        id: 'to',
        text: 'المرسَل إليها',
        x: 1,
        y: 0.27,
        fontPt: 7,
        align: DesignAlign.right),
    DesignItem(
        id: 'name',
        text: '[${LabelField.name}]',
        x: 1,
        y: 0.4,
        fontPt: 15,
        bold: true,
        align: DesignAlign.right),
    DesignItem(
        id: 'phone',
        text: '[${LabelField.phone}]',
        x: 1,
        y: 0.59,
        fontPt: 14,
        bold: true,
        align: DesignAlign.right),
    DesignItem(
        id: 'address',
        text: '[${LabelField.fullAddress}]',
        x: 1,
        y: 0.79,
        fontPt: 10,
        align: DesignAlign.right),
    DesignItem(
        id: 'notes',
        text: 'ملاحظة: [${LabelField.notes}]',
        x: 1,
        y: 1,
        fontPt: 8,
        align: DesignAlign.right),
  ]);

  static const classicFooter = DesignZone(heightMm: 36, items: [
    DesignItem(
        id: 'total',
        text: 'المبلغ (د.ج): [${LabelField.total}]',
        x: 1,
        y: 0,
        fontPt: 14,
        bold: true,
        align: DesignAlign.right),
    DesignItem(
        id: 'deposit',
        text: '[${LabelField.deposit}]',
        x: 1,
        y: 0.29,
        fontPt: 8,
        align: DesignAlign.right),
    DesignItem(
        id: 'barcode',
        type: DesignItemType.barcode,
        x: 0.5,
        y: 0.76,
        size: 0.3),
    DesignItem(
        id: 'code', text: '[${LabelField.number}]', x: 0.5, y: 1, fontPt: 7),
  ]);

  /// الباركود موجود دائماً: به تُعرف الطلبية عند التسليم.
  List<DesignItem> get footerWithBarcode =>
      footer.items.any((i) => i.type == DesignItemType.barcode) ||
              header.items.any((i) => i.type == DesignItemType.barcode)
          ? footer.items
          : [
              ...footer.items,
              const DesignItem(
                  id: 'barcode', type: DesignItemType.barcode, size: 0.3),
            ];

  LabelDesign copyWith(
          {bool? enabled, DesignZone? header, DesignZone? footer, String? font}) =>
      LabelDesign(
        enabled: enabled ?? this.enabled,
        header: header ?? this.header,
        footer: footer ?? this.footer,
        font: font ?? this.font,
      );

  Map<String, dynamic> toMap() => {
        'enabled': enabled,
        'header': header.toMap(),
        'footer': footer.toMap(),
        'font': font,
      };

  static LabelDesign fromMap(Object? raw) {
    if (raw is! Map) return const LabelDesign();
    return LabelDesign(
      enabled: raw['enabled'] == true,
      header: DesignZone.fromMap(raw['header'], classicHeader),
      footer: DesignZone.fromMap(raw['footer'], classicFooter),
      font: raw['font'] is String ? raw['font'] as String : 'amiri',
    );
  }
}

class PrintDesign {
  final ReceiptDesign receipt;
  final TicketDesign ticket;
  final LabelDesign label;

  /// الشعار PNG مرمّزاً base64. فارغ = لا شعار.
  final String logo;

  const PrintDesign({
    this.receipt = const ReceiptDesign(),
    this.ticket = const TicketDesign(),
    this.label = const LabelDesign(),
    this.logo = '',
  });

  /// حدّ الشعار بعد الترميز: مستند Firestore لا يتجاوز 1 ميغا.
  static const maxLogoChars = 700 * 1024;

  Uint8List? get logoBytes {
    if (logo.isEmpty) return null;
    try {
      return base64Decode(logo);
    } catch (_) {
      return null;
    }
  }

  PrintDesign copyWith(
          {ReceiptDesign? receipt,
          TicketDesign? ticket,
          LabelDesign? label,
          String? logo}) =>
      PrintDesign(
        receipt: receipt ?? this.receipt,
        ticket: ticket ?? this.ticket,
        label: label ?? this.label,
        logo: logo ?? this.logo,
      );

  Map<String, dynamic> toMap() => {
        'receipt': receipt.toMap(),
        'ticket': ticket.toMap(),
        'label': label.toMap(),
        'logo': logo,
      };

  factory PrintDesign.fromMap(Map<String, dynamic>? m) {
    if (m == null) return const PrintDesign();
    final logo = m['logo'];
    return PrintDesign(
      receipt: ReceiptDesign.fromMap(m['receipt']),
      ticket: TicketDesign.fromMap(m['ticket']),
      label: LabelDesign.fromMap(m['label']),
      logo: logo is String && logo.length <= maxLogoChars ? logo : '',
    );
  }

  String toJson() => jsonEncode(toMap());

  factory PrintDesign.fromJson(String raw) {
    try {
      final m = jsonDecode(raw);
      return PrintDesign.fromMap(m is Map<String, dynamic> ? m : null);
    } catch (_) {
      return const PrintDesign();
    }
  }
}

/// المعلومات التي تُملأ تلقائياً في الوصل، تُكتب بين معقوفين: [الزبون].
///
/// بالعربية لتفهمها المالكة، وبين [ ] لا { }: خطّ Amiri يقلب الأقواس
/// المعقوصة في السطر العربي فتظهر «}الزبون{».
abstract final class ReceiptField {
  static const store = 'اسم المحل';
  static const title = 'نوع الوصل';
  static const invoice = 'رقم الفاتورة';
  static const date = 'التاريخ';
  static const customer = 'الزبون';
  static const vip = 'زبون مميز';
  static const payment = 'طريقة الدفع';
  static const total = 'الإجمالي';

  static const all = [store, title, invoice, date, customer, vip, payment, total];
}

/// المعلومات التي تُملأ تلقائياً في ملصق الطلبية.
abstract final class LabelField {
  static const store = 'اسم المحل';
  static const number = 'رقم الطلبية';
  static const date = 'التاريخ';
  static const type = 'نوع الطلب';
  static const name = 'اسم الزبونة';
  static const phone = 'الهاتف';
  static const wilaya = 'الولاية';
  static const address = 'العنوان';
  static const fullAddress = 'العنوان الكامل';
  static const notes = 'ملاحظة';
  static const count = 'عدد القطع';
  static const total = 'المبلغ';
  static const deposit = 'العربون';

  static const all = [
    store,
    number,
    date,
    type,
    name,
    phone,
    wilaya,
    address,
    fullAddress,
    notes,
    count,
    total,
    deposit,
  ];
}

/// المعلومات التي تُملأ تلقائياً في التيكت.
abstract final class TicketField {
  static const store = 'اسم المحل';
  static const name = 'اسم المنتج';
  static const code = 'رقم الباركود';
  static const price = 'السعر';
  static const category = 'الفئة';

  static const all = [store, name, code, price, category];
}

final _field = RegExp(r'\[([^\[\]\n]+)\]');

/// يملأ المتغيّرات. السطر الذي فيه متغيّر فارغ يُحذف كله (لا «الزبون: »
/// بلا اسم)، والمتغيّر المجهول يبقى كما كُتب.
String fillTemplate(String template, Map<String, String> values) {
  final lines = <String>[];
  for (final line in template.split('\n')) {
    var empty = false;
    final filled = line.replaceAllMapped(_field, (m) {
      final value = values[m.group(1)!.trim()];
      if (value == null) return m.group(0)!;
      if (value.trim().isEmpty) empty = true;
      return value;
    });
    if (!empty) lines.add(filled);
  }
  return lines.join('\n');
}
