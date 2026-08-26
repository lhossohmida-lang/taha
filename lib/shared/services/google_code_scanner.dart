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

  /// نتيجة فحص توفّر وحدة الماسح — تُفحص مرّة واحدة لكل تشغيل.
  static bool? _moduleReady;

  /// هل وحدة ماسح جوجل منزَّلة على هذا الجهاز؟
  ///
  /// الوحدة تُنزَّل من خدمات جوجل، ولا تصل تلقائياً حين يُثبَّت التطبيق من
  /// ملف APK مباشرةً بدل متجر Play. الفحص هنا يمنع انتظاراً طويلاً أمام
  /// الزبونة: إن لم تكن جاهزة ننتقل فوراً إلى كاميرا التطبيق.
  static bool get isModuleReady => _moduleReady ?? false;

  /// يفحص التوفّر مرّة واحدة عند تشغيل التطبيق.
  ///
  /// الفحص هنا لا عند الضغط على زر المسح: تأخير ثانية أمام الزبونة غير
  /// مقبول، وما دامت النتيجة غير معروفة نستعمل كاميرا التطبيق فوراً.
  static Future<void> warmUp() async {
    if (!isAvailable || _moduleReady != null) return;
    try {
      final ok = await _channel
          .invokeMethod<bool>('isAvailable')
          .timeout(const Duration(seconds: 4));
      _moduleReady = ok ?? false;
    } catch (e) {
      debugPrint('GoogleCodeScanner: availability check failed -> $e');
      _moduleReady = false;
    }
  }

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
