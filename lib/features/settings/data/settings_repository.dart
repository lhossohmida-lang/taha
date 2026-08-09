import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../auth/presentation/providers/auth_provider.dart';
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

  const StoreSettings({this.pinHash = '', this.vipDiscountPercent = 0});

  bool get isLocked => pinHash.isNotEmpty;

  Map<String, dynamic> toMap() => {
        'pinHash': pinHash,
        'vipDiscountPercent': vipDiscountPercent,
      };

  factory StoreSettings.fromMap(Map<String, dynamic> m) => StoreSettings(
        pinHash: m['pinHash'] ?? '',
        vipDiscountPercent: (m['vipDiscountPercent'] ?? 0).toDouble(),
      );

  StoreSettings copyWith({String? pinHash, double? vipDiscountPercent}) =>
      StoreSettings(
        pinHash: pinHash ?? this.pinHash,
        vipDiscountPercent: vipDiscountPercent ?? this.vipDiscountPercent,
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
}

final storeSettingsProvider = StreamProvider<StoreSettings>((ref) {
  return ref.watch(settingsRepositoryProvider).watch();
});

/// نسبة تخفيض VIP الحالية.
final vipDiscountPercentProvider = Provider<double>((ref) {
  return ref.watch(storeSettingsProvider).value?.vipDiscountPercent ?? 0;
});

/// الأقسام المفتوحة في هذه الجلسة بعد إدخال الرقم السرّي.
/// يُمسح عند إغلاق التطبيق.
class UnlockNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void unlock() => state = true;
  void lock() => state = false;
}

final isUnlockedProvider = NotifierProvider<UnlockNotifier, bool>(UnlockNotifier.new);

/// المسارات المحمية بالرقم السرّي.
const protectedRoutes = ['/settings', '/inventory', '/reports'];

bool isProtectedRoute(String route) =>
    protectedRoutes.any((r) => route.startsWith(r));
