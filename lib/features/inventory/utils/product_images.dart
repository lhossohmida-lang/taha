import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../core/services/image_upload_service.dart';
import '../domain/models/product_model.dart';

/// المصدر الموحّد لصور المنتج — استعمله في كل مكان بدل قراءة الحقول مباشرة.
///
/// يدعم ثلاث حالات:
/// 1. منتج حديث: `images` مملوءة بروابط.
/// 2. منتج قديم مُرحَّل: `imageUrl` رابط http.
/// 3. منتج قديم لم يُرحَّل: `imageUrl` نصّ base64.
List<String> resolveImages(Product product) {
  if (product.images.isNotEmpty) return product.images;
  if (product.imageUrl.isEmpty) return const [];
  return [product.imageUrl];
}

/// أول صورة (الغلاف) أو `null`.
String? resolveCoverImage(Product product) {
  final images = resolveImages(product);
  return images.isEmpty ? null : images.first;
}

bool _isRemote(String source) =>
    source.startsWith('http://') || source.startsWith('https://');

/// يعرض صورة منتج أياً كان مصدرها (رابط أو base64 قديم).
class ProductImageView extends StatelessWidget {
  /// رابط http أو نصّ base64.
  final String source;
  final BoxFit fit;
  final double? width;
  final double? height;

  /// عرض النسخة المصغّرة (يُسرّع الشبكات والقوائم).
  final int? thumbnailWidth;

  const ProductImageView({
    super.key,
    required this.source,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.thumbnailWidth,
  });

  @override
  Widget build(BuildContext context) {
    if (source.isEmpty) return _placeholder();

    if (_isRemote(source)) {
      final url = thumbnailWidth != null
          ? ImageUploadService.thumbnail(source, width: thumbnailWidth!)
          : source;
      return Image.network(
        url,
        fit: fit,
        width: width,
        height: height,
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return _loading(progress.expectedTotalBytes == null
              ? null
              : progress.cumulativeBytesLoaded / progress.expectedTotalBytes!);
        },
        errorBuilder: (_, __, ___) => _placeholder(),
      );
    }

    // منتج قديم لم يُرحَّل بعد: الحقل يحمل base64 لا رابطاً.
    final bytes = _decodeBase64(source);
    if (bytes == null) return _placeholder();
    return Image.memory(bytes, fit: fit, width: width, height: height,
        errorBuilder: (_, __, ___) => _placeholder());
  }

  static Uint8List? _decodeBase64(String source) {
    try {
      return base64Decode(source);
    } catch (_) {
      return null;
    }
  }

  Widget _loading(double? value) => Container(
        width: width,
        height: height,
        color: const Color(0xFFF3EFF2),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2, value: value),
          ),
        ),
      );

  Widget _placeholder() => Container(
        width: width,
        height: height,
        color: const Color(0xFFF3EFF2),
        child: const Center(
          child: Icon(Icons.image_not_supported_outlined, color: Colors.grey),
        ),
      );
}

/// نسخة دائرية صغيرة تُستعمل في القوائم.
class ProductAvatar extends StatelessWidget {
  final Product product;
  final double radius;

  const ProductAvatar({super.key, required this.product, this.radius = 22});

  @override
  Widget build(BuildContext context) {
    final cover = resolveCoverImage(product);
    if (cover == null || cover.isEmpty) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
        child: Text(product.name.isNotEmpty ? product.name[0] : '?'),
      );
    }
    return ClipOval(
      child: SizedBox(
        width: radius * 2,
        height: radius * 2,
        child: ProductImageView(source: cover, thumbnailWidth: 120),
      ),
    );
  }
}
