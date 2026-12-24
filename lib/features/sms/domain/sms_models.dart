/// أنواع الرسائل التلقائية، ولكل نوع قالبه وتشغيله المستقلّ.
enum SmsType {
  lotteryWinner(
    'lotteryWinner',
    'فائز في القرعة',
    'تُرسل لكل فائز له رقم هاتف، لحظة السحب.',
    'مبروك {الاسم}! أنتِ من الفائزين في قرعة {المحل}. تفضّلي إلى المحل لاستلام هديتك.',
    true,
    ['{الاسم}', '{المحل}'],
  ),
  debtPayment(
    'debtPayment',
    'دفعة من دين',
    'حين يدفع الزبون جزءاً من دينه.',
    'شكراً {الاسم}، استلمنا دفعتك {المبلغ} دج. الباقي عليك {الباقي} دج. {المحل}',
    true,
    ['{الاسم}', '{المبلغ}', '{الباقي}', '{المحل}'],
  ),
  debtCleared(
    'debtCleared',
    'تسديد الدين كاملاً',
    'حين تُسدِّد دفعةٌ كلَّ ما تبقّى من الدين.',
    'شكراً {الاسم}، سدّدتِ دينك كاملاً ({المبلغ} دج). نتشرّف بزيارتك دائماً. {المحل}',
    true,
    ['{الاسم}', '{المبلغ}', '{المحل}'],
  ),
  debtOverdue(
    'debtOverdue',
    'تذكير بدين متأخّر',
    'حين يمرّ وقت طويل بلا دفعة على دين لم يُسدَّد.',
    'مرحباً {الاسم}، نذكّرك بأن عليك {الباقي} دج لدى {المحل}، آخر دفعة منذ {الأيام} يوماً. شكراً لتفهّمك.',
    true,
    ['{الاسم}', '{الباقي}', '{الأيام}', '{المحل}'],
  ),
  deposit(
    'deposit',
    'عربون (دفع جزء من السعر)',
    'حين يحجز الزبون سلعة ويدفع جزءاً من سعرها (فارسمون).',
    'شكراً {الاسم}، استلمنا عربون {المبلغ} دج من أصل {الإجمالي} دج. الباقي {الباقي} دج. {المحل}',
    true,
    ['{الاسم}', '{المبلغ}', '{الإجمالي}', '{الباقي}', '{المحل}'],
  ),
  reservationPayment(
    'reservationPayment',
    'دفعة فارسمون',
    'حين يدفع الزبون دفعة أخرى من ثمن سلعته المحجوزة.',
    'شكراً {الاسم}، استلمنا دفعة {المبلغ} دج من حجزك. الباقي {الباقي} دج. {المحل}',
    true,
    ['{الاسم}', '{المبلغ}', '{الإجمالي}', '{الباقي}', '{المحل}'],
  ),
  reservationCompleted(
    'reservationCompleted',
    'استلام الحجز',
    'حين يُكمل الزبون دفع الحجز (فارسمون) ويستلم سلعته.',
    'شكراً {الاسم}، استلمتِ طلبيتك من {المحل}. نتمنى أن تعجبك!',
    true,
    ['{الاسم}', '{الإجمالي}', '{المحل}'],
  ),
  creditSale(
    'creditSale',
    'شراء بالكريدي',
    'حين يُسجَّل على الزبون دين جديد عند البيع.',
    '{الاسم}، سجّلنا عليك {المبلغ} دج كريدي. مجموع ما عليك الآن {الباقي} دج. {المحل}',
    true,
    ['{الاسم}', '{المبلغ}', '{الباقي}', '{المحل}'],
  ),
  test(
    'test',
    'رسالة تجربة',
    'تُرسل يدوياً من صفحة الإعدادات للتأكّد أن الهاتف يرسل.',
    'رسالة تجربة من {المحل}: نظام الرسائل يعمل.',
    true,
    ['{المحل}'],
  );

  final String id;
  final String label;
  final String description;
  final String defaultTemplate;
  final bool defaultEnabled;
  final List<String> variables;

  const SmsType(
    this.id,
    this.label,
    this.description,
    this.defaultTemplate,
    this.defaultEnabled,
    this.variables,
  );

  static SmsType? fromId(String id) {
    for (final t in values) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// الأنواع التي تظهر في الإعدادات (التجربة لها زرّها الخاص).
  static List<SmsType> get configurable =>
      values.where((t) => t != SmsType.test).toList();
}

/// إعدادات الرسائل التلقائية، مشتركة بين كل أجهزة المحل
/// (`stores/{storeId}/settings/sms`).
class SmsSettings {
  /// المفتاح الرئيسي. مطفأ = لا تُنشأ أي رسالة تلقائية ولا يُرسل شيء.
  final bool enabled;

  /// الهاتف الذي يرسل (معرّف الجهاز في `sms_devices`). فارغ = لم يُختر بعد.
  final String senderDeviceId;

  /// شريحة الإرسال في الهاتف المختار. -1 = الشريحة الافتراضية للرسائل.
  final int senderSimId;

  /// اسم المحل كما يظهر في الرسائل مكان {المحل}.
  final String shopName;

  final Map<String, bool> typeEnabled;
  final Map<String, String> templates;

  /// بعد كم يوم بلا دفعة يُعدّ الدين متأخّراً.
  final int overdueAfterDays;

  /// كل كم يوم يُعاد التذكير ما دام لم يدفع.
  final int overdueRepeatDays;

  /// أقصى عدد تذكيرات لنفس الدين قبل أن يدفع شيئاً.
  final int overdueMaxReminders;

  /// ساعات الإرسال المسموحة (التذكيرات فقط تنتظرها؛ رسائل اللحظة تُرسل فوراً).
  final int sendFromHour;
  final int sendToHour;

  /// حماية: أقصى عدد رسائل في اليوم كله، ولنفس الرقم.
  final int dailyLimit;
  final int perPhoneDailyLimit;

  const SmsSettings({
    this.enabled = false,
    this.senderDeviceId = '',
    this.senderSimId = -1,
    this.shopName = 'محل طه',
    this.typeEnabled = const {},
    this.templates = const {},
    this.overdueAfterDays = 30,
    this.overdueRepeatDays = 7,
    this.overdueMaxReminders = 3,
    this.sendFromHour = 9,
    this.sendToHour = 20,
    this.dailyLimit = 100,
    this.perPhoneDailyLimit = 3,
  });

  bool isOn(SmsType type) =>
      enabled && (typeEnabled[type.id] ?? type.defaultEnabled);

  bool typeOn(SmsType type) => typeEnabled[type.id] ?? type.defaultEnabled;

  String templateFor(SmsType type) {
    final t = templates[type.id];
    return (t == null || t.trim().isEmpty) ? type.defaultTemplate : t;
  }

  bool get hasSender => senderDeviceId.isNotEmpty;

  Map<String, dynamic> toMap() => {
    'enabled': enabled,
    'senderDeviceId': senderDeviceId,
    'senderSimId': senderSimId,
    'shopName': shopName,
    'typeEnabled': typeEnabled,
    'templates': templates,
    'overdueAfterDays': overdueAfterDays,
    'overdueRepeatDays': overdueRepeatDays,
    'overdueMaxReminders': overdueMaxReminders,
    'sendFromHour': sendFromHour,
    'sendToHour': sendToHour,
    'dailyLimit': dailyLimit,
    'perPhoneDailyLimit': perPhoneDailyLimit,
  };

  static int _int(Object? v, int fallback, int min, int max) {
    if (v is! num || !v.isFinite) return fallback;
    return v.toInt().clamp(min, max);
  }

  factory SmsSettings.fromMap(Map<String, dynamic>? m) {
    if (m == null) return const SmsSettings();
    Map<String, T> typed<T>(Object? raw) => raw is Map
        ? {
            for (final e in raw.entries)
              if (e.value is T) '${e.key}': e.value as T,
          }
        : <String, T>{};
    final shop = '${m['shopName'] ?? ''}'.trim();
    return SmsSettings(
      enabled: m['enabled'] == true,
      senderDeviceId: '${m['senderDeviceId'] ?? ''}',
      senderSimId: _int(m['senderSimId'], -1, -1, 1 << 30),
      shopName: shop.isEmpty ? 'محل طه' : shop,
      typeEnabled: typed<bool>(m['typeEnabled']),
      templates: typed<String>(m['templates']),
      overdueAfterDays: _int(m['overdueAfterDays'], 30, 1, 365),
      overdueRepeatDays: _int(m['overdueRepeatDays'], 7, 1, 365),
      overdueMaxReminders: _int(m['overdueMaxReminders'], 3, 1, 20),
      sendFromHour: _int(m['sendFromHour'], 9, 0, 23),
      sendToHour: _int(m['sendToHour'], 20, 1, 24),
      dailyLimit: _int(m['dailyLimit'], 100, 1, 1000),
      perPhoneDailyLimit: _int(m['perPhoneDailyLimit'], 3, 1, 20),
    );
  }

  SmsSettings copyWith({
    bool? enabled,
    String? senderDeviceId,
    int? senderSimId,
    String? shopName,
    Map<String, bool>? typeEnabled,
    Map<String, String>? templates,
    int? overdueAfterDays,
    int? overdueRepeatDays,
    int? overdueMaxReminders,
    int? sendFromHour,
    int? sendToHour,
    int? dailyLimit,
    int? perPhoneDailyLimit,
  }) => SmsSettings(
    enabled: enabled ?? this.enabled,
    senderDeviceId: senderDeviceId ?? this.senderDeviceId,
    senderSimId: senderSimId ?? this.senderSimId,
    shopName: shopName ?? this.shopName,
    typeEnabled: typeEnabled ?? this.typeEnabled,
    templates: templates ?? this.templates,
    overdueAfterDays: overdueAfterDays ?? this.overdueAfterDays,
    overdueRepeatDays: overdueRepeatDays ?? this.overdueRepeatDays,
    overdueMaxReminders: overdueMaxReminders ?? this.overdueMaxReminders,
    sendFromHour: sendFromHour ?? this.sendFromHour,
    sendToHour: sendToHour ?? this.sendToHour,
    dailyLimit: dailyLimit ?? this.dailyLimit,
    perPhoneDailyLimit: perPhoneDailyLimit ?? this.perPhoneDailyLimit,
  );
}

/// حالات رسالة في الطابور.
abstract final class SmsStatus {
  /// تنتظر الهاتف المرسل.
  static const pending = 'pending';

  /// أخذها الهاتف وبدأ إرسالها. إن انقطع الهاتف في هذه اللحظة تبقى هكذا
  /// ولا يُعاد إرسالها تلقائياً أبداً (قد تكون وصلت)؛ تُعاد يدوياً فقط.
  static const sending = 'sending';
  static const sent = 'sent';
  static const failed = 'failed';

  /// لم تُرسل لأنها تجاوزت حدّ اليوم أو بقيت تنتظر أكثر من يوم.
  static const skipped = 'skipped';
  static const cancelled = 'cancelled';

  static String label(String s) => switch (s) {
    pending => 'في الانتظار',
    sending => 'قيد الإرسال',
    sent => 'أُرسلت',
    failed => 'فشلت',
    skipped => 'لم تُرسل',
    cancelled => 'أُلغيت',
    _ => s,
  };
}

/// رسالة في `stores/{storeId}/sms_outbox/{id}`.
///
/// المعرّف مبني من الحدث نفسه (مثلاً `debtPayment_<رقم الدفعة>`)، فالحدث
/// الواحد لا يُنتج رسالتين أبداً حتى لو سُجّل مرتين.
class SmsMessage {
  final String id;
  final SmsType type;
  final String phone;
  final String text;
  final String customerName;
  final String status;
  final DateTime createdAt;
  final DateTime? sentAt;
  final String error;
  final String claimedBy;

  /// لا تُرسل قبل هذا الوقت (التذكيرات تنتظر ساعات الإرسال).
  final DateTime? notBefore;

  /// علامة تجمع رسائل الموضوع نفسه (تذكيرات الدين نفسه) لعدّها.
  final String group;

  const SmsMessage({
    required this.id,
    required this.type,
    required this.phone,
    required this.text,
    this.customerName = '',
    this.status = SmsStatus.pending,
    required this.createdAt,
    this.sentAt,
    this.error = '',
    this.claimedBy = '',
    this.notBefore,
    this.group = '',
  });

  Map<String, dynamic> toMap() => {
    'type': type.id,
    'phone': phone,
    'text': text,
    'customerName': customerName,
    'status': status,
    'createdAt': createdAt.toIso8601String(),
    'sentAt': sentAt?.toIso8601String(),
    'error': error,
    'claimedBy': claimedBy,
    'notBefore': notBefore?.toIso8601String(),
    if (group.isNotEmpty) 'group': group,
  };

  factory SmsMessage.fromMap(String id, Map<String, dynamic> m) => SmsMessage(
    id: id,
    type: SmsType.fromId('${m['type'] ?? ''}') ?? SmsType.test,
    phone: '${m['phone'] ?? ''}',
    text: '${m['text'] ?? ''}',
    customerName: '${m['customerName'] ?? ''}',
    status: '${m['status'] ?? SmsStatus.pending}',
    createdAt: DateTime.tryParse('${m['createdAt'] ?? ''}') ?? DateTime(2000),
    sentAt: DateTime.tryParse('${m['sentAt'] ?? ''}'),
    error: '${m['error'] ?? ''}',
    claimedBy: '${m['claimedBy'] ?? ''}',
    notBefore: DateTime.tryParse('${m['notBefore'] ?? ''}'),
    group: '${m['group'] ?? ''}',
  );
}

/// هاتف أندرويد سُجّل كجهاز يمكنه الإرسال (`stores/{storeId}/sms_devices`).
class SmsDevice {
  final String id;
  final String name;
  final DateTime? lastSeen;
  final bool permissionGranted;

  /// الشرائح التي يراها الهاتف: المعرّف ← الوصف (مثلاً «SIM 1 • Djezzy»).
  final Map<int, String> sims;

  const SmsDevice({
    required this.id,
    required this.name,
    this.lastSeen,
    this.permissionGranted = false,
    this.sims = const {},
  });

  /// الهاتف فتح التطبيق في آخر ربع ساعة.
  bool onlineAt(DateTime now) =>
      lastSeen != null && now.difference(lastSeen!).inMinutes < 15;

  Map<String, dynamic> toMap() => {
    'name': name,
    'lastSeen': lastSeen?.toIso8601String(),
    'permissionGranted': permissionGranted,
    'sims': {for (final e in sims.entries) '${e.key}': e.value},
  };

  factory SmsDevice.fromMap(String id, Map<String, dynamic> m) => SmsDevice(
    id: id,
    name: '${m['name'] ?? 'هاتف'}',
    lastSeen: DateTime.tryParse('${m['lastSeen'] ?? ''}'),
    permissionGranted: m['permissionGranted'] == true,
    sims: m['sims'] is Map
        ? {
            for (final e in (m['sims'] as Map).entries)
              if (int.tryParse('${e.key}') != null)
                int.parse('${e.key}'): '${e.value}',
          }
        : const {},
  );
}
