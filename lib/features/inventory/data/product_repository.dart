import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/models/product_model.dart';
import '../../auth/presentation/providers/auth_provider.dart';

final productRepositoryProvider = Provider<ProductRepository>((ref) {
  final storeId = ref.watch(storeIdProvider);
  return ProductRepository(FirebaseFirestore.instance, storeId: storeId ?? '');
});

class ProductRepository {
  final FirebaseFirestore _firestore;
  final String storeId;

  ProductRepository(this._firestore, {required this.storeId});

  CollectionReference get _products =>
      _firestore.collection('stores').doc(storeId).collection('products');

  /// المرآة العامة التي يقرأها المتجر الإلكتروني.
  ///
  /// تحوي الحقول الآمنة فقط (انظر `Product.toPublicMap`) — لا سعر شراء ولا
  /// مورّد ولا باركود، لأن هذه المجموعة مقروءة من أي زائر على الإنترنت.
  CollectionReference get _publicProducts =>
      _firestore.collection('publicCatalog').doc(storeId).collection('products');

  /// صور محذوفة لم نستطع حذفها من خدمة الاستضافة (رفع unsigned لا يسمح
  /// بالحذف من العميل). تُنظَّف يدوياً من لوحة Cloudinary.
  CollectionReference get _orphanImages =>
      _firestore.collection('stores').doc(storeId).collection('orphanImages');

  Stream<List<Product>> watchProducts() {
    if (storeId.isEmpty) return Stream.value([]);
    return _products.snapshots().map((snapshot) {
      return snapshot.docs.map((doc) => Product.fromFirestore(doc)).toList();
    });
  }

  /// يكتب المنتج والمرآة معاً في عملية واحدة، فيظهر في المتجر فوراً.
  void _applyMirror(WriteBatch batch, Product product) {
    final mirrorRef = _publicProducts.doc(product.id);
    // المخزون الخاص لا يُنشر في المتجر إطلاقاً مهما كان publishedToStore.
    if (product.publishedToStore &&
        !product.specialStock &&
        !product.onlineStock) {
      batch.set(mirrorRef, product.toPublicMap());
    } else {
      // غير معروض = يُحذف من المرآة، لا يُكتب مخفياً (لا نسرّب ما لا يُعرض).
      batch.delete(mirrorRef);
    }
  }

  Future<void> addProduct(Product product) async {
    final batch = _firestore.batch();
    batch.set(_products.doc(product.id), product.toMap());
    _applyMirror(batch, product);
    await batch.commit();
  }

  Future<void> updateProduct(Product product) async {
    final batch = _firestore.batch();
    batch.update(_products.doc(product.id), product.toMap());
    _applyMirror(batch, product);
    await batch.commit();
  }

  Future<void> deleteProduct(String id) async {
    // نقرأ المنتج أولاً لتسجيل صوره قبل حذفه.
    final doc = await _products.doc(id).get();
    final product = doc.exists ? Product.fromFirestore(doc) : null;

    final batch = _firestore.batch();
    batch.delete(_products.doc(id));
    batch.delete(_publicProducts.doc(id));

    if (product != null && product.imagePublicIds.isNotEmpty) {
      batch.set(_orphanImages.doc(id), {
        'productName': product.name,
        'publicIds': product.imagePublicIds,
        'urls': product.images,
        'deletedAt': FieldValue.serverTimestamp(),
      });
    }

    await batch.commit();
  }

  /// نقل منتج إلى «المخزون الخاص» أو إرجاعه منه.
  ///
  /// النقل يُخرج قيمة المنتج من رأس المال (لأن المخزون الخاص مستثنى من
  /// الحساب) ويُخرجه من المتجر الإلكتروني. الإرجاع يعيد كل ذلك كما كان.
  Future<void> setSpecialStock(Product product, bool value) async {
    final updated = product.copyWith(specialStock: value);
    final batch = _firestore.batch();
    batch.update(_products.doc(product.id), {'specialStock': value});
    _applyMirror(batch, updated);
    await batch.commit();
  }

  /// نقل منتج إلى «المخزون الإلكتروني» أو إرجاعه منه.
  Future<void> setOnlineStock(Product product, bool value) async {
    final updated = product.copyWith(onlineStock: value);
    final batch = _firestore.batch();
    batch.update(_products.doc(product.id), {'onlineStock': value});
    _applyMirror(batch, updated);
    await batch.commit();
  }

  Future<Product?> getProductByBarcode(String barcode) async {
    final query = await _products.where('barcode', isEqualTo: barcode).limit(1).get();
    if (query.docs.isNotEmpty) {
      return Product.fromFirestore(query.docs.first);
    }
    return null;
  }

  /// وقف تزامن منتج واحد مع المتجر أو إعادته.
  ///
  /// الإيقاف يحذف المنتج من الكتالوج العام فوراً فيختفي من الموقع، ويبقى
  /// في المخزون كما هو. الإعادة تنشره من جديد.
  Future<void> setPublishedToStore(Product product, bool value) async {
    final updated = product.copyWith(publishedToStore: value);
    final batch = _firestore.batch();
    batch.update(_products.doc(product.id), {'publishedToStore': value});
    _applyMirror(batch, updated);
    await batch.commit();
  }

  /// إزالة التزامن عن كل المنتجات: يُفرَّغ الكتالوج العام ويصير المتجر
  /// الإلكتروني فارغاً، والمخزون لا يُمسّ.
  ///
  /// يرجع عدد المنتجات التي أُزيلت من المتجر.
  Future<int> unpublishAllFromStore() async {
    final productsSnap = await _products.get();
    final mirrorSnap = await _publicProducts.get();

    const chunkSize = 400;

    // 1) كل منتج يصير غير معروض، حتى لا تُعيده أي مزامنة لاحقة.
    final docs = productsSnap.docs;
    for (int i = 0; i < docs.length; i += chunkSize) {
      final batch = _firestore.batch();
      for (final doc in docs.skip(i).take(chunkSize)) {
        batch.update(doc.reference, {'publishedToStore': false});
      }
      await batch.commit();
    }

    // 2) تفريغ المرآة العامة نفسها.
    final mirrorDocs = mirrorSnap.docs;
    for (int i = 0; i < mirrorDocs.length; i += chunkSize) {
      final batch = _firestore.batch();
      for (final doc in mirrorDocs.skip(i).take(chunkSize)) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    }

    return mirrorDocs.length;
  }

  /// يعيد بناء المرآة العامة بالكامل من المخزون.
  ///
  /// يُستعمل لإصلاح أي انحراف (منتجات أُضيفت قبل تفعيل المرآة، أو فشل كتابة).
  /// يرجع (عدد المنشور، عدد المحذوف من المرآة).
  Future<({int published, int removed})> rebuildPublicCatalog() async {
    final productsSnap = await _products.get();
    final mirrorSnap = await _publicProducts.get();

    final liveIds = <String>{};
    int published = 0;
    int removed = 0;

    const chunkSize = 400;
    final docs = productsSnap.docs;

    for (int i = 0; i < docs.length; i += chunkSize) {
      final batch = _firestore.batch();
      for (final doc in docs.skip(i).take(chunkSize)) {
        final product = Product.fromFirestore(doc);
        liveIds.add(product.id);
        if (product.publishedToStore &&
            !product.specialStock &&
            !product.onlineStock) {
          batch.set(_publicProducts.doc(product.id), product.toPublicMap());
          published++;
        } else {
          batch.delete(_publicProducts.doc(product.id));
        }
      }
      await batch.commit();
    }

    // إزالة أي وثيقة في المرآة لم يعد لها منتج في المخزون.
    final stale = mirrorSnap.docs.where((d) => !liveIds.contains(d.id)).toList();
    for (int i = 0; i < stale.length; i += chunkSize) {
      final batch = _firestore.batch();
      for (final doc in stale.skip(i).take(chunkSize)) {
        batch.delete(doc.reference);
        removed++;
      }
      await batch.commit();
    }

    return (published: published, removed: removed);
  }
}
