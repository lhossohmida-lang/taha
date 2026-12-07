import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/auth/domain/models/user_model.dart';

/// الأقسام التي يمكن منحها لحاسوب الكاشير. «البيع» دائماً ضمنها.
const Map<String, String> kCashierScreens = {
  '/sales': 'البيع',
  '/credit': 'الكريديات',
  '/reservations': 'الفارسمون',
  '/orders': 'الطلبات',
};

/// دور **هذا الجهاز** (لا دور الحساب): رئيسي أو كاشير محدود.
///
/// صاحب المحل يفتح نفس حسابه على حاسوب ثانٍ للبيع، لكن دون أن يرى من يجلس
/// أمامه التقارير ورأس المال والمخزون. الإعداد محفوظ في الجهاز نفسه.
/// تنبيه: هذا تقييد للواجهة، لا حماية على مستوى قاعدة البيانات.
class DeviceMode {
  final bool isCashier;
  final List<String> screens;

  const DeviceMode({this.isCashier = false, this.screens = const ['/sales']});

  static const _kCashier = 'device.cashier';
  static const _kScreens = 'device.screens';

  static Future<DeviceMode> load() async {
    final prefs = await SharedPreferences.getInstance();
    return DeviceMode(
      isCashier: prefs.getBool(_kCashier) ?? false,
      screens: prefs.getStringList(_kScreens) ?? const ['/sales'],
    );
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kCashier, isCashier);
    await prefs.setStringList(_kScreens, screens);
  }

  /// يطبّق قيود الجهاز على المستخدم. حساب العامل مقيّد أصلاً فلا يُمسّ.
  UserModel restrict(UserModel user) {
    if (!isCashier || !user.isAdmin) return user;
    return UserModel(
      uid: user.uid,
      email: user.email,
      name: '${user.name} • كاشير',
      role: 'employee',
      allowedScreens: ['/sales', ...screens.where((s) => s != '/sales')],
      createdAt: user.createdAt,
      storeId: user.storeId,
    );
  }
}

class DeviceModeNotifier extends Notifier<DeviceMode> {
  DeviceModeNotifier([this._initial = const DeviceMode()]);

  final DeviceMode _initial;

  @override
  DeviceMode build() => _initial;

  Future<void> set(DeviceMode mode) async {
    state = mode;
    await mode.save();
  }
}

final deviceModeProvider =
    NotifierProvider<DeviceModeNotifier, DeviceMode>(DeviceModeNotifier.new);
