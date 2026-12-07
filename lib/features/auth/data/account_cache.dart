import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/models/user_model.dart';

/// ما وصل عن الحساب: [fromCache] يعني أن الخادم لم يؤكّده بعد.
typedef AccountSnapshot = ({UserModel? user, bool fromCache});

/// آخر بيانات حساب أكّدها الخادم، محفوظة في الجهاز لتفتح الواجهة بلا إنترنت.
class AccountCache {
  static String _key(String uid) => 'account.$uid';

  static Future<UserModel?> load(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key(uid));
      if (raw == null) return null;
      return UserModel.fromMap(jsonDecode(raw) as Map<String, dynamic>, uid);
    } catch (_) {
      return null; // محفوظ تالف: نتصرّف كأنه غير موجود.
    }
  }

  static Future<void> save(UserModel user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(user.uid), jsonEncode(user.toMap()));
  }

  static Future<void> clear(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(uid));
  }
}

/// المحفوظ أولاً، ثم ما يؤكّده الخادم.
///
/// انقطاع الشبكة (خطأ، أو «غير موجود» من ذاكرة محلية فارغة) لا يمحو المحفوظ؛
/// لا يمحوه إلا خادم يقول إن الحساب لم يعد في المحل.
Stream<UserModel?> accountStream(
  String uid,
  Stream<AccountSnapshot> Function(UserModel? cached) remote,
) async* {
  final cached = await AccountCache.load(uid);
  if (cached != null) yield cached;
  try {
    await for (final event in remote(cached)) {
      final user = event.user;
      if (user != null) {
        await AccountCache.save(user);
        yield user;
      } else if (!event.fromCache) {
        await AccountCache.clear(uid);
        yield null;
      }
    }
  } catch (_) {
    if (cached == null) rethrow;
  }
}
