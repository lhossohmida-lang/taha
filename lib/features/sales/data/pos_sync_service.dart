import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../auth/presentation/providers/auth_provider.dart';
import '../../../shared/services/device_mode.dart';
import '../domain/models/sale_model.dart';

/// معرّف فريد لهذه الجلسة (هذا الجهاز)، يُستعمل لتجاهل التعديلات
/// التي أرسلها هذا الجهاز نفسه وعدم الدخول في حلقة لا نهائية.
final String posDeviceId = const Uuid().v4();

/// أقصى عمر لسلة مشتركة قادمة من جهاز آخر. أي سلة أقدم من ذلك تُتجاهل
/// حتى لا تعود سلة قديمة للظهور بعد إعادة تشغيل التطبيق.
const Duration _maxSharedCartAge = Duration(hours: 12);

final posSyncServiceProvider = Provider<PosSyncService?>((ref) {
  final storeId = ref.watch(storeIdProvider);
  if (storeId == null || storeId.isEmpty) return null;
  // حاسوب الكاشير له سلّته المستقلة وإلا محا كل بائع سلّة الآخر.
  if (ref.watch(deviceModeProvider).isCashier) return null;
  final service = PosSyncService(FirebaseFirestore.instance, storeId: storeId);
  ref.onDispose(service.dispose);
  return service;
});

/// مزامنة آنية لسلة نقطة البيع بين كل الأجهزة المفتوحة على نفس المحل
/// (الهاتف والحاسوب). أي منتج يُضاف من الهاتف يظهر فوراً في الحاسوب والعكس.
class PosSyncService {
  final FirebaseFirestore _firestore;
  final String storeId;
  Timer? _debounce;

  PosSyncService(this._firestore, {required this.storeId});

  DocumentReference<Map<String, dynamic>> get _cartDoc => _firestore
      .collection('stores')
      .doc(storeId)
      .collection('pos_sync')
      .doc('shared_cart');

  Stream<DocumentSnapshot<Map<String, dynamic>>> watchSharedCart() =>
      _cartDoc.snapshots();

  /// إرسال حالة السلة الحالية للأجهزة الأخرى (مع تجميع التعديلات السريعة).
  void publishDebounced({
    required List<SaleItem> items,
    required double discount,
  }) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 200), () {
      // بدون انتظار: عند انقطاع الشبكة يحتفظ Firestore بالكتابة محلياً
      // ويُرسلها عند عودة الاتصال. نلتقط أي خطأ حتى لا يظهر للمستخدم.
      publish(items: items, discount: discount).catchError((Object error) {
        debugPrint('PosSync: publish failed -> $error');
      });
    });
  }

  Future<void> publish({
    required List<SaleItem> items,
    required double discount,
  }) {
    return _cartDoc.set({
      'items': items.map((item) => item.toMap()).toList(),
      'discount': discount,
      'deviceId': posDeviceId,
      'updatedAt': DateTime.now().toIso8601String(),
    });
  }

  /// يقرأ محتوى مستند السلة المشتركة، ويرجع `null` إذا كان صادراً من هذا
  /// الجهاز أو قديماً جداً.
  static SharedCart? parse(DocumentSnapshot<Map<String, dynamic>> snapshot) {
    final data = snapshot.data();
    if (data == null) return null;
    if (data['deviceId'] == posDeviceId) return null;

    final updatedAtRaw = data['updatedAt'];
    if (updatedAtRaw is String) {
      final updatedAt = DateTime.tryParse(updatedAtRaw);
      if (updatedAt != null &&
          DateTime.now().difference(updatedAt) > _maxSharedCartAge) {
        return null;
      }
    }

    final rawItems = data['items'] as List? ?? const [];
    return SharedCart(
      items: rawItems
          .whereType<Map>()
          .map((raw) => SaleItem.fromMap(Map<String, dynamic>.from(raw)))
          .toList(),
      discount: (data['discount'] ?? 0.0).toDouble(),
    );
  }

  void dispose() {
    _debounce?.cancel();
    _debounce = null;
  }
}

class SharedCart {
  final List<SaleItem> items;
  final double discount;

  const SharedCart({required this.items, required this.discount});
}
