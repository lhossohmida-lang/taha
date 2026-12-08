import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../auth/presentation/providers/auth_provider.dart';
import '../../employees/domain/attendance.dart';
import '../domain/models/print_settings.dart';

const _kPrintSettingsKey = 'print_settings_v1';

/// إعدادات الطباعة — محلية لأن الطابعات تختلف من جهاز لآخر.
class PrintSettingsNotifier extends Notifier<PrintSettings> {
  @override
  PrintSettings build() {
    _load();
    return const PrintSettings();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kPrintSettingsKey);
      if (raw != null) state = PrintSettings.fromJson(raw);
    } catch (e) {
      debugPrint('PrintSettings: load failed -> $e');
    }
  }

  Future<void> save(PrintSettings settings) async {
    state = settings;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kPrintSettingsKey, settings.toJson());
    } catch (e) {
      debugPrint('PrintSettings: save failed -> $e');
    }
  }

  Future<void> resetToDefaults() => save(const PrintSettings());
}

final printSettingsProvider =
    NotifierProvider<PrintSettingsNotifier, PrintSettings>(PrintSettingsNotifier.new);

/// إعدادات المحل المشتركة (رقم سرّي + نسبة تخفيض VIP) — في Firestore
/// لتسري على كل الأجهزة.
class StoreSettings {
  /// بصمة الرقم السرّي (SHA-256). فارغة = لا قفل.
  final String pinHash;

  /// نسبة التخفيض التلقائي لزبائن VIP (٪).
  final double vipDiscountPercent;

  /// لحظة آخر إغلاق للصندوق. كل ما قبلها لا يُحتسب في التقارير،
  /// فيبدأ «اليوم» الجديد فوراً بدل انتظار منتصف الليل.
  final DateTime? lastDayClose;

  /// ساعات اليوم الكامل ونصف اليوم لحساب أيام العمال. 0 = بالصباح والمساء.
  final double fullDayHours;
  final double halfDayHours;

  const StoreSettings({
    this.pinHash = '',
    this.vipDiscountPercent = 0,
    this.lastDayClose,
    this.fullDayHours = 0,
    this.halfDayHours = 0,
  });

  WorkHours get workHours =>
      WorkHours(fullDay: fullDayHours, halfDay: halfDayHours);

  bool get isLocked => pinHash.isNotEmpty;

  Map<String, dynamic> toMap() => {
        'pinHash': pinHash,
        'vipDiscountPercent': vipDiscountPercent,
        'lastDayClose': lastDayClose?.toIso8601String(),
        'fullDayHours': fullDayHours,
        'halfDayHours': halfDayHours,
      };

  factory StoreSettings.fromMap(Map<String, dynamic> m) => StoreSettings(
        pinHash: m['pinHash'] ?? '',
        vipDiscountPercent: (m['vipDiscountPercent'] ?? 0).toDouble(),
        lastDayClose: m['lastDayClose'] is String
            ? DateTime.tryParse(m['lastDayClose'])
            : null,
        fullDayHours: _hours(m['fullDayHours']),
        halfDayHours: _hours(m['halfDayHours']),
      );

  static double _hours(Object? v) =>
      v is num && v.isFinite ? v.toDouble().clamp(0, 24).toDouble() : 0;

  StoreSettings copyWith({
    String? pinHash,
    double? vipDiscountPercent,
    DateTime? lastDayClose,
    double? fullDayHours,
    double? halfDayHours,
  }) =>
      StoreSettings(
        pinHash: pinHash ?? this.pinHash,
        vipDiscountPercent: vipDiscountPercent ?? this.vipDiscountPercent,
        lastDayClose: lastDayClose ?? this.lastDayClose,
        fullDayHours: fullDayHours ?? this.fullDayHours,
        halfDayHours: halfDayHours ?? this.halfDayHours,
      );
}

String hashPin(String pin) =>
    sha256.convert(utf8.encode('taha::${pin.trim()}')).toString();

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  final storeId = ref.watch(storeIdProvider);
  return SettingsRepository(FirebaseFirestore.instance, storeId: storeId ?? '');
});

class SettingsRepository {
  final FirebaseFirestore _firestore;
  final String storeId;

  SettingsRepository(this._firestore, {required this.storeId});

  DocumentReference get _doc =>
      _firestore.collection('stores').doc(storeId).collection('settings').doc('general');

  Stream<StoreSettings> watch() {
    if (storeId.isEmpty) return Stream.value(const StoreSettings());
    return _doc.snapshots().map((d) => d.exists
        ? StoreSettings.fromMap(d.data() as Map<String, dynamic>)
        : const StoreSettings());
  }

  Future<void> setPin(String pin) =>
      _doc.set({'pinHash': pin.isEmpty ? '' : hashPin(pin)}, SetOptions(merge: true));

  Future<void> setVipDiscount(double percent) =>
      _doc.set({'vipDiscountPercent': percent}, SetOptions(merge: true));

  /// مدّة اليوم الكامل ونصف اليوم (ساعات) لحساب أيام العمال.
  Future<void> setWorkHours({double? fullDay, double? halfDay}) => _doc.set({
        if (fullDay != null) 'fullDayHours': fullDay,
        if (halfDay != null) 'halfDayHours': halfDay,
      }, SetOptions(merge: true));

  /// يبدأ يوماً جديداً فوراً: كل ما قبل هذه اللحظة يخرج من تقارير «اليوم».
  Future<void> closeDay(DateTime at) =>
      _doc.set({'lastDayClose': at.toIso8601String()}, SetOptions(merge: true));
}

final storeSettingsProvider = StreamProvider<StoreSettings>((ref) {
  return ref.watch(settingsRepositoryProvider).watch();
});

/// لحظة آخر إغلاق للصندوق (بداية اليوم المحاسبي الحالي).
final lastDayCloseProvider = Provider<DateTime?>((ref) {
  return ref.watch(storeSettingsProvider).value?.lastDayClose;
});

/// نسبة تخفيض VIP الحالية.
final vipDiscountPercentProvider = Provider<double>((ref) {
  return ref.watch(storeSettingsProvider).value?.vipDiscountPercent ?? 0;
});

/// مدّة اليوم ونصف اليوم لحساب حضور العمال.
final workHoursProvider = Provider<WorkHours>((ref) {
  return ref.watch(storeSettingsProvider).value?.workHours ?? const WorkHours();
});

/// الأقسام المفتوحة في هذه الجلسة بعد إدخال الرقم السرّي.
///
/// لكل قسم قفله المستقلّ: فتح «الإعدادات» لا يفتح «المخزون» ولا «التقارير».
/// يُمسح كله عند إغلاق التطبيق.
class UnlockNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => <String>{};

  void unlock(String section) => state = {...state, section};

  void lockAll() => state = <String>{};

  bool isUnlocked(String section) => state.contains(section);
}

final unlockedSectionsProvider =
    NotifierProvider<UnlockNotifier, Set<String>>(UnlockNotifier.new);

/// هل هذا القسم مفتوح الآن؟
final sectionUnlockedProvider = Provider.family<bool, String>((ref, section) {
  return ref.watch(unlockedSectionsProvider).contains(section);
});
