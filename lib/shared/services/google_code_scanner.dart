import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// ماسح الباركود الرسمي من جوجل (Google Code Scanner).
///
/// هو الماسح نفسه الذي يظهر بالزوايا الملوّنة وسطر «Scanned by Google» —
/// مبنيّ على ML Kit داخل خدمات جوجل، فيه تركيز وتقريب تلقائيان، ولا يطلب
/// صلاحية الكاميرا لأن خدمات جوجل هي التي تفتحها نيابةً عن التطبيق.
///
/// متاح على أندرويد فقط. على ويندوز وبقية المنصّات نرجع إلى كاميرا التطبيق
/// (`BarcodeScannerDialog`) — انظر [isAvailable].
class GoogleCodeScanner {
  static const _channel = MethodChannel('taha.boutique/code_scanner');

  /// آخر سبب فشل — يُعرض للمستخدم بدل الصمت عند الرجوع للماسح البديل.
  static String? lastError;

  static bool get isAvailable => !kIsWeb && Platform.isAndroid;

  /// يفتح ماسح جوجل ويرجع الباركود، أو `null` إن ألغى المستخدم.
  ///
  /// يرمي [PlatformException] إن تعذّر تشغيل الماسح (خدمات جوجل غير متوفّرة
  /// أو فشل تنزيل وحدة الماسح)، ليتمكّن النداء من الرجوع إلى البديل.
  static Future<String?> scan() async {
    if (!isAvailable) {
      throw PlatformException(
        code: 'unavailable',
        message: 'ماسح جوجل متاح على أندرويد فقط',
      );
    }
    final value = await _channel.invokeMethod<String>('scan');
    final code = value?.trim();
    return (code == null || code.isEmpty) ? null : code;
  }

  /// يحاول ماسح جوجل، وإن فشل يُسجّل السبب ويرجع `false` ليستعمل النداء
  /// الماسح البديل. النتيجة تُمرَّر عبر [onCode].
  static Future<bool> tryScan(void Function(String code) onCode) async {
    if (!isAvailable) return false;
    try {
      final code = await scan();
      if (code != null) onCode(code);
      // الإلغاء نجاح أيضاً: المستخدم أغلق الماسح عمداً.
      lastError = null;
      return true;
    } catch (e) {
      lastError = e is PlatformException ? (e.message ?? e.code) : e.toString();
      debugPrint('GoogleCodeScanner: failed -> $lastError');
      return false;
    }
  }
}
