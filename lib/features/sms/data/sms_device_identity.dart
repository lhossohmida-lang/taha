import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// معرّف ثابت لهذا الجهاز (يُنشأ مرة ويبقى في ذاكرة الجهاز)، ليُعرف أي هاتف
/// هو الذي اختير للإرسال.
abstract final class SmsDeviceIdentity {
  static const _key = 'sms_device_id_v1';
  static String? _cached;

  static Future<String> id() async {
    if (_cached != null) return _cached!;
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString(_key);
    if (id == null || id.isEmpty) {
      id = const Uuid().v4();
      await prefs.setString(_key, id);
    }
    return _cached = id;
  }
}
