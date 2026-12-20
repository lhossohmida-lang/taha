import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// فشل الإرسال من الهاتف، بسبب مفهوم للبائع.
class SmsSendException implements Exception {
  final String message;
  const SmsSendException(this.message);
  @override
  String toString() => message;
}

/// إرسال الرسائل من شريحة الهاتف نفسه.
abstract class SmsTransport {
  /// هذا الجهاز يستطيع الإرسال (هاتف أندرويد فقط).
  bool get supported;
  Future<bool> hasPermission();

  /// يطلب صلاحية إرسال الرسائل (وقراءة الشرائح لاختيار الشريحة).
  Future<bool> requestPermission();

  /// الشرائح الموجودة: المعرّف ← الوصف.
  Future<Map<int, String>> sims();

  /// يرسل ويعود فقط بعد أن يؤكّد الهاتف خروج الرسالة، أو يرمي
  /// [SmsSendException]. [simId] = -1 للشريحة الافتراضية.
  Future<void> send(String phone, String text, {int simId = -1});
}

final smsTransportProvider = Provider<SmsTransport>(
  (ref) => AndroidSmsTransport(),
);

class AndroidSmsTransport implements SmsTransport {
  static const _channel = MethodChannel('taha.boutique/sms');

  @override
  bool get supported => !kIsWeb && Platform.isAndroid;

  @override
  Future<bool> hasPermission() async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('hasPermission') ?? false;
    } catch (e) {
      debugPrint('sms hasPermission: $e');
      return false;
    }
  }

  @override
  Future<bool> requestPermission() async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('requestPermission') ?? false;
    } catch (e) {
      debugPrint('sms requestPermission: $e');
      return false;
    }
  }

  @override
  Future<Map<int, String>> sims() async {
    if (!supported) return const {};
    try {
      final raw = await _channel.invokeMethod<Map>('sims') ?? const {};
      return {
        for (final e in raw.entries)
          if (int.tryParse('${e.key}') != null)
            int.parse('${e.key}'): '${e.value}',
      };
    } catch (e) {
      debugPrint('sms sims: $e');
      return const {};
    }
  }

  @override
  Future<void> send(String phone, String text, {int simId = -1}) async {
    if (!supported) {
      throw const SmsSendException(
        'هذا الجهاز لا يرسل الرسائل (هاتف أندرويد فقط)',
      );
    }
    try {
      await _channel.invokeMethod<void>('send', {
        'phone': phone,
        'text': text,
        'simId': simId,
      });
    } on PlatformException catch (e) {
      throw SmsSendException(_explain(e.code, e.message));
    }
  }

  static String _explain(String code, String? message) => switch (code) {
    'no_permission' => 'لا توجد صلاحية إرسال الرسائل على هذا الهاتف',
    'no_service' => 'لا توجد تغطية (الشريحة خارج الشبكة)',
    'radio_off' => 'وضع الطيران مفعّل أو الشبكة مطفأة',
    'null_pdu' || 'generic' => 'رفضت الشبكة الرسالة (تحقّق من الرصيد)',
    'no_report' => 'لم يؤكّد الهاتف خروج الرسالة — قد تكون أُرسلت',
    'bad_sim' => 'الشريحة المختارة غير موجودة في الهاتف',
    _ => message?.isNotEmpty == true ? message! : 'تعذّر الإرسال ($code)',
  };
}
