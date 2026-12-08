class AppConstants {
  static const String appName = 'taha.boutiqeu';

  /// الاسم الذي يُطبع في أعلى كل وصل / فاتورة.
  static const String storeDisplayName = 'محل طه للألبسة النسائية';

  /// كلمة سرّ فتح التطبيق نفسه — تُطلب مع كل تشغيل من أيقونة سطح المكتب.
  ///
  /// هذه ليست حماية للبيانات (البيانات محمية بحساب Firebase والرمز السرّي
  /// للأقسام)، بل منع من يفتح الحاسوب من رؤية الواجهة أصلاً.
  static const String appPassword = 'taha';

  /// إصدار التطبيق — يطابق pubspec.yaml (يُحدّثهما tool/release.ps1).
  static const String appVersion = '1.2.0';

  /// مستودع الإصدارات الذي يُفحص عن التحديثات.
  static const String updateRepo = 'lhossohmida-lang/taha';
}

/// عنوان المتجر الإلكتروني المنشور.
const String kOnlineStoreUrl = 'https://taha-dusky.vercel.app';
