import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/models/product_model.dart';
import '../../data/product_repository.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

/// ─── الإصلاح الجذري لمشكلة عدم ظهور المنتجات في حساب العامل ─────────────
///
/// كل StreamProvider يقرأ storeId مباشرة من بيانات المستخدم وينشئ
/// ProductRepository محلياً بالقيمة الصحيحة، بدلاً من الاعتماد على
/// productRepositoryProvider الذي قد يُبنى بـ storeId فارغ في بداية
/// جلسة العامل قبل أن تصل بيانات المستخدم.

/// كل المنتجات كما هي في قاعدة البيانات، بما فيها المخزون الخاص.
///
/// يبقى في حالة loading حتى تصبح بيانات المستخدم جاهزة (storeId معروف).
final allProductsProvider = StreamProvider<List<Product>>((ref) {
  final userAsync = ref.watch(currentUserProvider);
  return userAsync.when(
    loading: () => const Stream.empty(),
    error: (e, st) => Stream.error(e, st),
    data: (user) {
      if (user == null || user.storeId.isEmpty) {
        return Stream.value(const <Product>[]);
      }
      // إنشاء Repository مباشرة بـ storeId الصحيح المُستخرج من بيانات المستخدم.
      final repo = ProductRepository(FirebaseFirestore.instance, storeId: user.storeId);
      return repo.watchProducts();
    },
  );
});

/// المخزون العادي: ما يُباع ويُحتسب في رأس المال والزكاة.
///
/// المخزون الخاص مستبعَد هنا عمداً — هذا ما يجعل قيمته تخرج من رأس المال
/// بمجرّد نقله، وتعود بمجرّد إرجاعه.
final inventoryProvider = StreamProvider<List<Product>>((ref) {
  final userAsync = ref.watch(currentUserProvider);
  return userAsync.when(
    loading: () => const Stream.empty(),
    error: (e, st) => Stream.error(e, st),
    data: (user) {
      if (user == null || user.storeId.isEmpty) {
        return Stream.value(const <Product>[]);
      }
      final repo = ProductRepository(FirebaseFirestore.instance, storeId: user.storeId);
      return repo
          .watchProducts()
          .map((all) => all.where((p) => !p.specialStock && !p.onlineStock).toList());
    },
  );
});

/// المخزون الخاص وحده.
final specialStockProvider = StreamProvider<List<Product>>((ref) {
  final userAsync = ref.watch(currentUserProvider);
  return userAsync.when(
    loading: () => const Stream.empty(),
    error: (e, st) => Stream.error(e, st),
    data: (user) {
      if (user == null || user.storeId.isEmpty) return Stream.value(const <Product>[]);
      final repo = ProductRepository(FirebaseFirestore.instance, storeId: user.storeId);
      return repo
          .watchProducts()
          .map((all) => all.where((p) => p.specialStock).toList());
    },
  );
});

/// المخزون الإلكتروني وحده.
final onlineStockProvider = StreamProvider<List<Product>>((ref) {
  final userAsync = ref.watch(currentUserProvider);
  return userAsync.when(
    loading: () => const Stream.empty(),
    error: (e, st) => Stream.error(e, st),
    data: (user) {
      if (user == null || user.storeId.isEmpty) return Stream.value(const <Product>[]);
      final repo = ProductRepository(FirebaseFirestore.instance, storeId: user.storeId);
      return repo
          .watchProducts()
          .map((all) => all.where((p) => p.onlineStock).toList());
    },
  );
});

/// قيمة المخزون الإلكتروني بسعر الشراء.
final onlineStockValueProvider = Provider<double>((ref) {
  final list = ref.watch(onlineStockProvider).value ?? const <Product>[];
  return list.fold<double>(0.0, (acc, p) => acc + p.purchasePrice * p.quantity);
});

/// قيمة المخزون الخاص بسعر الشراء — تُعرض في رأس القسم.
final specialStockValueProvider = Provider<double>((ref) {
  final list = ref.watch(specialStockProvider).value ?? const <Product>[];
  return list.fold<double>(0.0, (acc, p) => acc + p.purchasePrice * p.quantity);
});
