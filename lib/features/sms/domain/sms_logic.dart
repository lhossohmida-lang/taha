import 'sms_models.dart';

/// يوحّد رقم هاتف جزائري إلى الصيغة المحلية `0XXXXXXXXX`.
///
/// يقبل المسافات والشرطات و`+213` و`00213` و`213`. يرجع `null` إن لم يكن
/// رقماً جوالاً جزائرياً صالحاً (05/06/07 متبوعة بـ 8 أرقام)، فلا تُرسل له
/// رسالة.
String? normalizePhone(String raw) {
  var s = raw.trim();
  // أرقام عربية-هندية ← لاتينية.
  const eastern = '٠١٢٣٤٥٦٧٨٩';
  final buf = StringBuffer();
  for (final ch in s.split('')) {
    final i = eastern.indexOf(ch);
    buf.write(i >= 0 ? '$i' : ch);
  }
  s = buf.toString().replaceAll(RegExp(r'[\s\-\.\(\)]'), '');
  if (s.startsWith('+213')) {
    s = '0${s.substring(4)}';
  } else if (s.startsWith('00213')) {
    s = '0${s.substring(5)}';
  } else if (s.startsWith('213') && s.length == 12) {
    s = '0${s.substring(3)}';
  } else if (s.length == 9 && RegExp(r'^[567]').hasMatch(s)) {
    s = '0$s';
  }
  return RegExp(r'^0[567]\d{8}$').hasMatch(s) ? s : null;
}

/// مبلغ بالدينار للرسائل: «2500» أو «2500.50».
String formatAmount(double v) {
  final r = (v * 100).roundToDouble() / 100;
  return r == r.roundToDouble() ? r.round().toString() : r.toStringAsFixed(2);
}

/// يملأ القالب بالقيم. المتغيّر غير المعروف يبقى كما هو حتى يلاحظه البائع.
String renderTemplate(String template, Map<String, String> values) {
  var out = template;
  values.forEach((k, v) => out = out.replaceAll(k, v));
  return out.replaceAll(RegExp(r'[ \t]+'), ' ').trim();
}

/// عدد أجزاء الرسالة: النص العربي يأخذ 70 حرفاً في الرسالة الواحدة
/// (67 حين تُقسّم)، واللاتيني 160 (153).
int smsParts(String text) {
  if (text.isEmpty) return 0;
  final unicode = text.runes.any((r) => r > 0x7F);
  final single = unicode ? 70 : 160;
  final multi = unicode ? 67 : 153;
  final len = text.runes.length;
  if (len <= single) return 1;
  return (len / multi).ceil();
}

/// مفتاح اليوم (للحدود اليومية): `2026-12-21`.
String dayKey(DateTime t) =>
    '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

/// هل [t] داخل ساعات الإرسال؟ (`from` مشمولة، `to` غير مشمولة).
bool withinSendingHours(DateTime t, SmsSettings s) {
  if (s.sendFromHour == s.sendToHour) return true;
  final h = t.hour;
  if (s.sendFromHour < s.sendToHour) {
    return h >= s.sendFromHour && h < s.sendToHour;
  }
  return h >= s.sendFromHour || h < s.sendToHour;
}

/// فترة التذكير الحالية لدين متأخّر (0 للأولى)، أو `null` إن لم يتأخّر.
///
/// التذكير الأول بعد [SmsSettings.overdueAfterDays] يوماً من آخر دفعة (أو من
/// فتح الحساب إن لم يدفع شيئاً)، ثم واحد كل [SmsSettings.overdueRepeatDays].
/// أي دفعة جديدة تبدأ العدّ من جديد. أقصى عدد للتذكيرات يُحسب من الرسائل
/// التي خرجت فعلاً (انظر [overdueGroup])، فالدين القديم جداً يأخذ تذكيره
/// الأول عادياً حين يُشغَّل النظام.
int? overduePeriod({
  required double remaining,
  required DateTime lastActivity,
  required DateTime now,
  required SmsSettings settings,
}) {
  if (remaining < 1) return null;
  final days = now.difference(lastActivity).inDays;
  if (days < settings.overdueAfterDays) return null;
  return (days - settings.overdueAfterDays) ~/ settings.overdueRepeatDays;
}

/// كل تذكيرات الدين نفسه منذ آخر دفعة تحمل هذه العلامة (لعدّها).
String overdueGroup(String accountId, DateTime lastActivity) =>
    'debt_${accountId}_${lastActivity.millisecondsSinceEpoch}';

/// معرّف رسالة التذكير: واحد لكل فترة، فلا يُرسل التذكير نفسه مرتين.
String overdueMessageId(String accountId, DateTime lastActivity, int period) =>
    'debtOverdue_${accountId}_${lastActivity.millisecondsSinceEpoch}_p$period';

/// يبني نص الرسالة لنوع معيّن.
String buildSmsText(
  SmsSettings settings,
  SmsType type, {
  String name = '',
  double? amount,
  double? remaining,
  double? total,
  int? days,
}) {
  return renderTemplate(settings.templateFor(type), {
    '{الاسم}': name.trim(),
    '{المحل}': settings.shopName,
    if (amount != null) '{المبلغ}': formatAmount(amount),
    if (remaining != null) '{الباقي}': formatAmount(remaining),
    if (total != null) '{الإجمالي}': formatAmount(total),
    if (days != null) '{الأيام}': '$days',
  });
}

/// قيم تجريبية لمعاينة القالب في الإعدادات.
String previewSms(SmsSettings settings, SmsType type) => buildSmsText(
  settings,
  type,
  name: 'أمينة',
  amount: 2000,
  remaining: 3500,
  total: 5500,
  days: 35,
);
