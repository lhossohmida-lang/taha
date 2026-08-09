import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/pos_sync_service.dart';
import '../../domain/models/sale_model.dart';
import '../../../inventory/domain/models/product_model.dart';

final cartProvider = NotifierProvider<CartNotifier, List<SaleItem>>(() {
  return CartNotifier();
});

final globalDiscountProvider = NotifierProvider<GlobalDiscountNotifier, double>(() {
  return GlobalDiscountNotifier();
});

class GlobalDiscountNotifier extends Notifier<double> {
  @override
  double build() => 0.0;

  void updateDiscount(double value) {
    state = value;
    ref.read(posSyncServiceProvider)?.publishDebounced(
          items: ref.read(cartProvider),
          discount: value,
        );
  }

  /// تطبيق قيمة قادمة من جهاز آخر (بدون إعادة إرسالها).
  void applyRemote(double value) {
    if (state != value) state = value;
  }
}

class CartNotifier extends Notifier<List<SaleItem>> {
  bool _applyingRemote = false;

  @override
  List<SaleItem> build() {
    final sync = ref.watch(posSyncServiceProvider);
    if (sync != null) {
      // انقطاع الشبكة ليس خطأ يستحق إيقاف نقطة البيع: Firestore يعمل من
      // الذاكرة المحلية ويُعيد المزامنة تلقائياً عند عودة الاتصال، لذلك
      // نسجّل الخطأ فقط ولا نُظهر رسالة للمستخدم.
      final subscription = sync.watchSharedCart().listen(
        _onRemoteChange,
        onError: (Object error) {
          debugPrint('PosSync: shared cart stream error -> $error');
        },
        cancelOnError: false,
      );
      ref.onDispose(subscription.cancel);
    }
    return [];
  }

  /// يستقبل تعديلات السلة القادمة من جهاز آخر (الهاتف أو الحاسوب).
  void _onRemoteChange(DocumentSnapshot<Map<String, dynamic>> snapshot) {
    final shared = PosSyncService.parse(snapshot);
    if (shared == null) return;

    _applyingRemote = true;
    try {
      state = shared.items;
      ref.read(globalDiscountProvider.notifier).applyRemote(shared.discount);
    } finally {
      _applyingRemote = false;
    }
  }

  /// إرسال حالة السلة الحالية إلى بقية الأجهزة.
  void _syncToOtherDevices() {
    if (_applyingRemote) return;
    ref.read(posSyncServiceProvider)?.publishDebounced(
          items: state,
          discount: ref.read(globalDiscountProvider),
        );
  }

  void addProduct(Product product, {int quantity = 1}) {
    final existingIndex = state.indexWhere((item) => item.product.id == product.id);
    if (existingIndex >= 0) {
      final updatedItems = [...state];
      final existingItem = updatedItems[existingIndex];
      updatedItems[existingIndex] = SaleItem(
        product: product,
        quantity: existingItem.quantity + quantity,
        unitPrice: existingItem.unitPrice,
      );
      state = updatedItems;
    } else {
      state = [
        ...state,
        SaleItem(product: product, quantity: quantity, unitPrice: product.sellPrice),
      ];
    }
    _syncToOtherDevices();
  }

  void updatePrice(Product product, double newPrice) {
    final existingIndex = state.indexWhere((item) => item.product.id == product.id);
    if (existingIndex >= 0) {
      final updatedItems = [...state];
      updatedItems[existingIndex] = SaleItem(
        product: product,
        quantity: updatedItems[existingIndex].quantity,
        unitPrice: newPrice,
      );
      state = updatedItems;
      _syncToOtherDevices();
    }
  }

  void updateQuantity(Product product, int quantity) {
    if (quantity <= 0) {
      removeProduct(product);
      return;
    }
    final existingIndex = state.indexWhere((item) => item.product.id == product.id);
    if (existingIndex >= 0) {
      final updatedItems = [...state];
      updatedItems[existingIndex] = SaleItem(
        product: product,
        quantity: quantity,
        unitPrice: updatedItems[existingIndex].unitPrice,
      );
      state = updatedItems;
      _syncToOtherDevices();
    }
  }

  void removeProduct(Product product) {
    state = state.where((item) => item.product.id != product.id).toList();
    _syncToOtherDevices();
  }

  void clearCart() {
    state = [];
    _syncToOtherDevices();
  }

  /// يستبدل محتوى السلة بالكامل (استعادة سلة معلّقة).
  void replaceAll(List<SaleItem> items) {
    state = [...items];
    _syncToOtherDevices();
  }

  double get totalAmount {
    return state.fold(0.0, (sum, item) => sum + item.total);
  }
}
