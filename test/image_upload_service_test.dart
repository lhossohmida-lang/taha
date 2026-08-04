import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:taha_boutique/core/config/app_config.dart';
import 'package:taha_boutique/core/services/image_upload_service.dart';

/// اختبار حيّ لمسار الصور: ضغط ثم رفع فعلي إلى Cloudinary.
///
/// ملاحظة: لا نستدعي `TestWidgetsFlutterBinding.ensureInitialized()` عمداً —
/// فهو يعترض كل طلبات HTTP ويُرجع 400، ما يجعل اختبار الرفع الحقيقي مستحيلاً.
void main() {
  /// صورة شبيهة بصورة منتج حقيقية (تفاصيل + ضجيج) بحجم 2400×1800.
  Uint8List buildLargePhoto() {
    final rng = Random(7);
    final image = img.Image(width: 2400, height: 1800);
    for (int y = 0; y < image.height; y++) {
      for (int x = 0; x < image.width; x++) {
        final base = (x * 255) ~/ image.width;
        image.setPixelRgb(
          x,
          y,
          (base + rng.nextInt(40)).clamp(0, 255),
          ((y * 255) ~/ image.height + rng.nextInt(40)).clamp(0, 255),
          (160 + rng.nextInt(40)).clamp(0, 255),
        );
      }
    }
    return Uint8List.fromList(img.encodePng(image));
  }

  test('الضغط يصغّر الأبعاد وينتج JPEG معقول الحجم', () {
    final original = buildLargePhoto();
    final compressed = ImageUploadService.compress(original);

    final decoded = img.decodeImage(compressed)!;
    // البُعد الأكبر يُصغَّر إلى الحد الأقصى مع الحفاظ على النسبة.
    expect(decoded.width, AppConfig.maxImageDimension);
    expect(decoded.height, (AppConfig.maxImageDimension * 1800 / 2400).round());

    // على صورة واقعية (فيها تفاصيل) الضغط يقلّص الحجم فعلاً.
    expect(compressed.length, lessThan(original.length));
    // ويبقى بعيداً جداً عن حدّ وثيقة Firestore (1 ميبي بايت).
    expect(compressed.length, lessThan(1024 * 1024));

    // ignore: avoid_print
    print('الأصل ${(original.length / 1024).round()} ك.ب '
        '→ بعد الضغط ${(compressed.length / 1024).round()} ك.ب '
        '(${decoded.width}×${decoded.height})');
  });

  test('الإعدادات مضبوطة', () {
    expect(AppConfig.isImageHostingConfigured, isTrue);
    expect(AppConfig.cloudinaryCloudName, isNotEmpty);
    expect(AppConfig.cloudinaryUploadPreset, isNotEmpty);
  });

  test('رفع فعلي إلى Cloudinary يُرجع رابطاً صالحاً', () async {
    final bytes = buildLargePhoto();
    final progress = <double>[];

    final result = await ImageUploadService.upload(
      bytes: bytes,
      folder: 'taha/_selftest',
      fileName: 'dart_selftest.jpg',
      onProgress: progress.add,
    );

    expect(result.url, startsWith('https://res.cloudinary.com/'));
    expect(result.publicId, isNotEmpty);
    expect(progress.last, 1.0);

    final thumb = ImageUploadService.thumbnail(result.url, width: 400);
    expect(thumb, contains('/upload/w_400,q_auto,f_auto/'));

    // ignore: avoid_print
    print('الرابط: ${result.url}');
    // ignore: avoid_print
    print('delete_token متاح: ${result.deleteToken != null}');
  }, timeout: const Timeout(Duration(minutes: 3)));
}
