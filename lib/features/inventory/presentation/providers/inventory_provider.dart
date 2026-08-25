import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/models/product_model.dart';
import '../../data/product_repository.dart';

/// كل المنتجات كما هي في قاعدة البيانات، بما فيها المخزون الخاص.
final allProductsProvider = StreamProvider<List<Product>>((ref) {
  final repository = ref.watch(productRepositoryProvider);
  return repository.watchProducts();
});

/// المخزون العادي: ما يُباع ويُحتسب في رأس المال والزكاة.
///
/// المخزون الخاص مستبعَد هنا عمداً — هذا ما يجعل قيمته تخرج من رأس المال
/// بمجرّد نقله، وتعود بمجرّد إرجاعه.
final inventoryProvider = StreamProvider<List<Product>>((ref) {
  final repository = ref.watch(productRepositoryProvider);
  return repository
      .watchProducts()
      .map((all) => all.where((p) => !p.specialStock && !p.onlineStock).toList());
});

/// المخزون الخاص وحده.
final specialStockProvider = StreamProvider<List<Product>>((ref) {
  final repository = ref.watch(productRepositoryProvider);
  return repository
      .watchProducts()
      .map((all) => all.where((p) => p.specialStock).toList());
});

/// المخزون الإلكتروني وحده.
final onlineStockProvider = StreamProvider<List<Product>>((ref) {
  final repository = ref.watch(productRepositoryProvider);
  return repository
      .watchProducts()
      .map((all) => all.where((p) => p.onlineStock).toList());
});

/// قيمة المخزون الإلكتروني بسعر الشراء.
final onlineStockValueProvider = Provider<double>((ref) {
  final list = ref.watch(onlineStockProvider).value ?? const <Product>[];
  return list.fold<double>(0.0, (sum, p) => sum + p.purchasePrice * p.quantity);
});

/// قيمة المخزون الخاص بسعر الشراء — تُعرض في رأس القسم.
final specialStockValueProvider = Provider<double>((ref) {
  final list = ref.watch(specialStockProvider).value ?? const <Product>[];
  return list.fold<double>(0.0, (sum, p) => sum + p.purchasePrice * p.quantity);
});
