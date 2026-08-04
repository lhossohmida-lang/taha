/// إعدادات خارجية تُحقن وقت البناء عبر `--dart-define`.
///
/// مثال:
/// ```
/// flutter build windows --release ^
///   --dart-define=CLOUDINARY_CLOUD_NAME=xxxx ^
///   --dart-define=CLOUDINARY_UPLOAD_PRESET=yyyy
/// ```
///
/// ملاحظة أمنية: `upload_preset` من نوع unsigned مصمَّم أصلاً ليكون ظاهراً في
/// العميل، فلا خطر من وجوده داخل التطبيق. أما `api_secret` فيجب ألّا يدخل
/// التطبيق إطلاقاً.
class AppConfig {
  static const String cloudinaryCloudName =
      String.fromEnvironment('CLOUDINARY_CLOUD_NAME', defaultValue: 'klupmytb');

  static const String cloudinaryUploadPreset =
      String.fromEnvironment('CLOUDINARY_UPLOAD_PRESET', defaultValue: 'tahaaa');

  static bool get isImageHostingConfigured =>
      cloudinaryCloudName.isNotEmpty && cloudinaryUploadPreset.isNotEmpty;

  /// أقصى عدد صور للمنتج الواحد.
  static const int maxProductImages = 8;

  /// أقصى بُعد للصورة بعد الضغط (بكسل).
  static const int maxImageDimension = 1600;

  /// جودة ضغط JPEG.
  static const int imageQuality = 80;
}
