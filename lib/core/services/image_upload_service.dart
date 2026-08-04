import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;

import '../config/app_config.dart';

/// نتيجة رفع صورة واحدة إلى Cloudinary.
class UploadedImage {
  /// الرابط النهائي (https) الذي يُحفظ في Firestore ويقرأه المتجر.
  final String url;

  /// معرّف الملف داخل Cloudinary (يُحفظ لتنظيف الصور اليتيمة لاحقاً).
  final String publicId;

  /// رمز حذف صالح ~10 دقائق فقط بعد الرفع (الرفع غير الموقّع لا يسمح بأكثر).
  final String? deleteToken;

  const UploadedImage({
    required this.url,
    required this.publicId,
    this.deleteToken,
  });
}

class ImageUploadException implements Exception {
  final String message;
  const ImageUploadException(this.message);

  @override
  String toString() => message;
}

/// رفع صور المنتجات.
///
/// نستعمل Cloudinary لا Firebase Storage لأن Cloud Storage صار يتطلّب خطة
/// Blaze (بطاقة بنكية). الرفع غير الموقّع (unsigned preset) يعمل من العميل
/// مباشرة وضمن الحصّة المجانية.
class ImageUploadService {
  static const String _apiBase = 'https://api.cloudinary.com/v1_1';

  /// يضغط الصورة قبل الرفع.
  ///
  /// ضروري لأن `image_picker` يتجاهل `maxWidth`/`imageQuality` على ويندوز
  /// (هناك هو مجرّد غلاف حول `file_selector`)، فصورة كاميرا بحجم 6MB كانت
  /// تُرفع كما هي.
  static Uint8List compress(
    Uint8List bytes, {
    int maxDimension = AppConfig.maxImageDimension,
    int quality = AppConfig.imageQuality,
  }) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      throw const ImageUploadException('تعذّرت قراءة الصورة — قد تكون تالفة أو بصيغة غير مدعومة');
    }

    img.Image resized = decoded;
    if (decoded.width > maxDimension || decoded.height > maxDimension) {
      // نحافظ على النسبة: نصغّر البُعد الأكبر إلى الحد الأقصى.
      if (decoded.width >= decoded.height) {
        resized = img.copyResize(decoded, width: maxDimension, interpolation: img.Interpolation.average);
      } else {
        resized = img.copyResize(decoded, height: maxDimension, interpolation: img.Interpolation.average);
      }
    }

    return Uint8List.fromList(img.encodeJpg(resized, quality: quality));
  }

  /// يضغط في خيط منفصل حتى لا تتجمّد الواجهة مع الصور الكبيرة.
  static Future<Uint8List> compressInBackground(Uint8List bytes) {
    return compute(_compressEntry, bytes);
  }

  static Uint8List _compressEntry(Uint8List bytes) => compress(bytes);

  /// يرفع صورة واحدة ويُبلّغ عن التقدّم عبر [onProgress] (0.0 → 1.0).
  static Future<UploadedImage> upload({
    required Uint8List bytes,
    required String folder,
    String? fileName,
    void Function(double progress)? onProgress,
  }) async {
    if (!AppConfig.isImageHostingConfigured) {
      throw const ImageUploadException(
        'خدمة الصور غير مُعدّة. أضف CLOUDINARY_CLOUD_NAME و CLOUDINARY_UPLOAD_PRESET عند البناء.',
      );
    }

    onProgress?.call(0.05);
    final compressed = await compressInBackground(bytes);
    onProgress?.call(0.25);

    final uri = Uri.parse('$_apiBase/${AppConfig.cloudinaryCloudName}/image/upload');
    final request = http.MultipartRequest('POST', uri)
      ..fields['upload_preset'] = AppConfig.cloudinaryUploadPreset
      ..fields['folder'] = folder
      ..files.add(http.MultipartFile.fromBytes(
        'file',
        compressed,
        filename: fileName ?? 'product.jpg',
      ));

    http.StreamedResponse response;
    try {
      response = await request.send().timeout(const Duration(seconds: 90));
    } on TimeoutException {
      throw const ImageUploadException('انتهت مهلة الرفع — تحقّق من الاتصال بالإنترنت');
    } catch (e) {
      throw ImageUploadException('تعذّر الاتصال بخدمة الصور: $e');
    }

    onProgress?.call(0.85);
    final body = await response.stream.bytesToString();

    if (response.statusCode != 200) {
      String detail = 'رمز الخطأ ${response.statusCode}';
      try {
        final decoded = jsonDecode(body);
        final error = decoded is Map ? decoded['error'] : null;
        final message = error is Map ? error['message'] : null;
        if (message is String && message.isNotEmpty) detail = message;
      } catch (_) {}
      throw ImageUploadException('فشل رفع الصورة: $detail');
    }

    final data = jsonDecode(body) as Map<String, dynamic>;
    final url = (data['secure_url'] ?? data['url']) as String?;
    if (url == null || url.isEmpty) {
      throw const ImageUploadException('فشل رفع الصورة: لم يُرجع الخادم رابطاً');
    }

    onProgress?.call(1.0);
    return UploadedImage(
      url: url,
      publicId: (data['public_id'] ?? '') as String,
      deleteToken: data['delete_token'] as String?,
    );
  }

  /// حذف صورة رُفعت للتوّ (صالح ~10 دقائق). يُستعمل عند التراجع قبل الحفظ.
  static Future<bool> deleteByToken(String token) async {
    if (!AppConfig.isImageHostingConfigured) return false;
    try {
      final uri = Uri.parse('$_apiBase/${AppConfig.cloudinaryCloudName}/delete_by_token');
      final response = await http
          .post(uri, body: {'token': token})
          .timeout(const Duration(seconds: 20));
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('ImageUploadService: deleteByToken failed -> $e');
      return false;
    }
  }

  /// يضيف تحويلات Cloudinary للحصول على نسخة مصغّرة سريعة التحميل.
  ///
  /// يعمل فقط مع روابط Cloudinary؛ أي رابط آخر يُرجع كما هو.
  static String thumbnail(String url, {int width = 400}) {
    if (!url.contains('res.cloudinary.com') || !url.contains('/upload/')) {
      return url;
    }
    return url.replaceFirst('/upload/', '/upload/w_$width,q_auto,f_auto/');
  }
}
