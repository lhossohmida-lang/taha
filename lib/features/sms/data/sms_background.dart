import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// إبقاء الهاتف المرسل يعمل والتطبيق في الخلفية أو الشاشة مطفأة.
///
/// بدونها يوقف أندرويد التطبيق بعد دقائق، فتنتظر الرسائل حتى يفتحه البائع.
abstract final class SmsBackground {
  static const _channel = MethodChannel('taha.boutique/sms');

  static bool get _supported => !kIsWeb && Platform.isAndroid;

  static Future<void> keepAlive(bool on) => _call('keepAlive', {'on': on});

  /// يطلب استثناء التطبيق من توفير البطارية (نافذة أندرويد نفسه).
  static Future<void> allowInBackground() => _call('allowInBackground');

  static Future<void> _call(String method, [Object? args]) async {
    if (!_supported) return;
    try {
      await _channel.invokeMethod<void>(method, args);
    } catch (e) {
      debugPrint('sms $method: $e');
    }
  }
}
