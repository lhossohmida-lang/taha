import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../domain/models/print_design.dart';

/// يجهّز صورة الشعار للحفظ: يصغّرها ويحوّلها PNG بترميز base64.
///
/// الطابعة الحرارية لا تحتاج أكثر من 600 نقطة عرضاً، والمستند المشترك لا
/// يتّسع لأكثر من [PrintDesign.maxLogoChars]. null = ليست صورة نقرؤها.
/// تُشغَّل في compute حتى لا تتجمّد الواجهة.
String? prepareLogo(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null || decoded.width == 0 || decoded.height == 0) return null;
  var width = math.min(decoded.width, 600);
  while (width >= 40) {
    final image = decoded.width > width
        ? img.copyResize(decoded,
            width: width, interpolation: img.Interpolation.average)
        : decoded;
    final encoded = base64Encode(img.encodePng(image, singleFrame: true, level: 9));
    if (encoded.length <= PrintDesign.maxLogoChars) return encoded;
    width = (width * 0.7).floor();
  }
  return null;
}
