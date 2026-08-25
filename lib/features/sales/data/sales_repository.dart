import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/models/sale_model.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../../inventory/domain/models/product_model.dart';
import '../../reports/presentation/providers/reports_provider.dart'
    show kRefundType;
import 'package:uuid/uuid.dart';

final salesRepositoryProvider = Provider<SalesRepository>((ref) {
  final storeId = ref.watch(storeIdProvider);
  return SalesRepository(FirebaseFirestore.instance, storeId: storeId ?? '');
});

class SalesRepository {
  final FirebaseFirestore _firestore;
  final String storeId;

  SalesRepository(this._firestore, {required this.storeId});

  DocumentReference get _storeDoc =>
      _firestore.collection('stores').doc(storeId);

  CollectionReference get _sales => _storeDoc.collection('sales');
  CollectionReference get _products => _storeDoc.collection('products');
  CollectionReference get _cashbox => _storeDoc.collection('cashbox_transactions');

  Future<void> processSale(Sale sale) async {
    // Step 1: Read all product documents first (outside transaction - works on Flutter Web)
    final productDocs = <String, DocumentSnapshot>{};
    for (var item in sale.items) {
      // Find the product by document ID (which equals product.id after our fix)
      final productRef = _products.doc(item.product.id);
      final productDoc = await productRef.get();
      
      if (!productDoc.exists) {
        // Fallback: try to find by querying the 'id' field for legacy products
        final query = await _products
            .where('barcode', isEqualTo: item.product.barcode)
            .limit(1)
            .get();
        
        if (query.docs.isEmpty) {
          throw Exception('المنتج غير موجود في قاعدة البيانات: ${item.product.name}');
        }
        productDocs[item.product.id] = query.docs.first;
      } else {
        productDocs[item.product.id] = productDoc;
      }

      final data = productDocs[item.product.id]!.data() as Map<String, dynamic>? ?? {};
      final currentQty = (data['quantity'] ?? 0) as num;
      if (currentQty < item.quantity) {
        throw Exception('الكمية غير كافية للمنتج: ${item.product.name}. المتوفر: $currentQty، المطلوب: ${item.quantity}');
      }
    }

    // Step 2: Use a WriteBatch for all writes (atomic, works on Flutter Web)
    final batch = _firestore.batch();

    // 2a. Add the sale record
    final saleRef = _sales.doc(sale.id);
    batch.set(saleRef, sale.toMap());

    // 2b. Deduct product quantities
    for (var item in sale.items) {
      final doc = productDocs[item.product.id]!;
      final data = doc.data() as Map<String, dynamic>? ?? {};
      final currentQty = (data['quantity'] ?? 0) as num;
      batch.update(doc.reference, {'quantity': currentQty.toInt() - item.quantity});
    }

    // 2c. Register cashbox transaction if paid in cash
    if (sale.paymentMethod == 'نقدًا') {
      final cashTxRef = _cashbox.doc(const Uuid().v4());
      batch.set(cashTxRef, {
        'type': 'Income',
        'amount': sale.totalAmount,
        'note': 'مبيعات فاتورة ${sale.id}',
        'timestamp': sale.timestamp.toIso8601String(),
        'userId': sale.cashierId,
        // الربط بالفاتورة يسمح بحذفها من صندوق النقود مع إرجاع المخزون.
        'saleId': sale.id,
      });
    }

    await batch.commit();
  }

  Future<Sale?> getSale(String saleId) async {
    final doc = await _sales.doc(saleId).get();
    if (!doc.exists) return null;
    return Sale.fromFirestore(doc);
  }

  /// يحلّ مرجع المنتج في المخزون: بالمعرّف أولاً ثم بالباركود للبيانات القديمة.
  Future<DocumentReference?> _resolveProductRef(SaleItem item) async {
    if (item.product.id.isNotEmpty) {
      final byId = _products.doc(item.product.id);
      if ((await byId.get()).exists) return byId;
    }
    if (item.product.barcode.isNotEmpty) {
      final query = await _products
          .where('barcode', isEqualTo: item.product.barcode)
          .limit(1)
          .get();
      if (query.docs.isNotEmpty) return query.docs.first.reference;
    }
    return null; // المنتج محذوف من المخزون: نتجاهله بدل إفشال العملية كلها
  }

  /// حذف فاتورة نهائياً مع:
  /// 1. إرجاع كل منتجاتها إلى المخزون،
  /// 2. حذف حركتها في صندوق النقود،
  /// 3. حذفها من سجل التقارير.
  ///
  /// تعمل من أي واجهة (التقارير أو صندوق النقود) بنفس النتيجة.
  Future<void> deleteSaleEverywhere(Sale sale) async {
    // القراءات أولاً (خارج الـ batch حتى تعمل على الويب أيضاً)
    final productRefs = <DocumentReference, int>{};
    for (final item in sale.items) {
      final ref = await _resolveProductRef(item);
      if (ref == null) continue;
      productRefs[ref] = (productRefs[ref] ?? 0) + item.quantity;
    }

    // حركات صندوق النقود المرتبطة بالفاتورة
    final linkedCash = await _cashbox.where('saleId', isEqualTo: sale.id).get();
    // البيانات القديمة لم تكن تحمل saleId، نبحث عنها بالملاحظة
    final legacyCash = await _cashbox
        .where('note', isEqualTo: 'مبيعات فاتورة ${sale.id}')
        .get();

    final batch = _firestore.batch();

    for (final entry in productRefs.entries) {
      batch.update(entry.key, {'quantity': FieldValue.increment(entry.value)});
    }
    for (final doc in linkedCash.docs) {
      batch.delete(doc.reference);
    }
    for (final doc in legacyCash.docs) {
      batch.delete(doc.reference);
    }

    batch.delete(_sales.doc(sale.id));

    await batch.commit();
  }

  /// إرجاع منتج من فاتورة.
  ///
  /// [itemIndex] موضع السطر داخل الفاتورة. المطابقة بالمعرّف وحدها لا تكفي:
  /// السلة صارت تضع كل قطعة في سطر مستقلّ، فقد يتكرّر المنتج نفسه مرّتين
  /// في الفاتورة، والمطابقة بالمعرّف كانت تُنقص السطرين معاً.
  Future<void> returnProductFromSale({
    required Sale sale,
    required SaleItem returnedItem,
    required int returnQuantity,
    required String currentUserId,
    int? itemIndex,
  }) async {
    final batch = _firestore.batch();
    final double refundAmount = returnedItem.unitPrice * returnQuantity;
    final double newTotalAmount = sale.totalAmount - refundAmount;

    // Resolve product ID if it's missing (legacy data)
    String productId = returnedItem.product.id;
    if (productId.isEmpty) {
      final query = await _products
          .where('barcode', isEqualTo: returnedItem.product.barcode)
          .limit(1)
          .get();
      if (query.docs.isEmpty) {
        throw Exception('المنتج غير موجود في المخزون لإرجاعه: ${returnedItem.product.name}');
      }
      productId = query.docs.first.id;
    }

    // 1. Update the Sale document
    final saleRef = _sales.doc(sale.id);
    
    // نحدّد السطر المقصود بموضعه إن مُرّر، وإلّا بأول تطابق (بيانات قديمة).
    var targetIndex = itemIndex ?? -1;
    if (targetIndex < 0 || targetIndex >= sale.items.length) {
      targetIndex = sale.items.indexWhere((item) =>
          (item.product.id.isNotEmpty &&
              item.product.id == returnedItem.product.id) ||
          (item.product.barcode.isNotEmpty &&
              item.product.barcode == returnedItem.product.barcode));
    }
    if (targetIndex < 0) {
      throw Exception('لم يُعثر على المنتج داخل الفاتورة');
    }
    if (returnQuantity > sale.items[targetIndex].quantity) {
      throw Exception('الكمية المُرجعة أكبر من المباعة');
    }

    final updatedItems = <SaleItem>[];
    for (int i = 0; i < sale.items.length; i++) {
      final item = sale.items[i];
      if (i != targetIndex) {
        updatedItems.add(item);
        continue;
      }
      final remaining = item.quantity - returnQuantity;
      if (remaining > 0) {
        updatedItems.add(SaleItem(
          product: item.product,
          quantity: remaining,
          unitPrice: item.unitPrice,
        ));
      }
    }

    if (updatedItems.isEmpty) {
      batch.delete(saleRef);
    } else {
      batch.update(saleRef, {
        'items': updatedItems.map((x) => x.toMap()).toList(),
        'totalAmount': newTotalAmount,
      });
    }

    // 2. Restock product in inventory
    final productRef = _products.doc(productId);
    batch.update(productRef, {
      'quantity': FieldValue.increment(returnQuantity),
    });

    // 3. النقود تخرج من الصندوق فقط إن كانت دخلت إليه أصلاً.
    //
    // البيع النقدي سجّل دخلاً، فالإرجاع يُخرج المبلغ. أمّا الكريدي
    // والفارسمون فلم يدخل منهما نقد إلى الصندوق، فإخراج نقد عند إرجاعهما
    // يُنقص الرصيد بمال لم يُقبض أصلاً.
    //
    // والنوع Refund لا Expense: الإرجاع إلغاء بيع لا مصروف على المحل،
    // والفاتورة نفسها نقصت أعلاه فنقصت المبيعات والفائدة تلقائياً.
    if (sale.paymentMethod == 'نقدًا') {
      final cashTxRef = _cashbox.doc(const Uuid().v4());
      batch.set(cashTxRef, {
        'type': kRefundType,
        'amount': refundAmount,
        'note': 'إرجاع منتج من فاتورة ${sale.id.substring(0, 8).toUpperCase()}',
        'timestamp': DateTime.now().toIso8601String(),
        'userId': currentUserId,
        'saleId': sale.id,
      });
    }

    await batch.commit();
  }

  /// استبدال منتج داخل فاتورة بمنتج آخر.
  ///
  /// يُرجع القديم إلى المخزون ويُنقص الجديد منه، ويُصحّح مجموع الفاتورة،
  /// ويسجّل فرق السعر في الصندوق: زيادة إن كان الجديد أغلى، خروج إن كان أرخص.
  /// السعر الافتراضي للجديد هو سعر بيعه، ويمكن تمرير [newUnitPrice] لتثبيت غيره.
  Future<void> replaceProductInSale({
    required Sale sale,
    required SaleItem oldItem,
    required Product newProduct,
    required int quantity,
    double? newUnitPrice,
    required String currentUserId,
    int? itemIndex,
  }) async {
    if (quantity <= 0 || quantity > oldItem.quantity) {
      throw Exception('كمية الاستبدال غير صحيحة');
    }

    final unitPrice = newUnitPrice ?? newProduct.sellPrice;

    // القراءات قبل الـ batch
    final oldRef = await _resolveProductRef(oldItem);
    final newRef = _products.doc(newProduct.id);
    if (!(await newRef.get()).exists) {
      throw Exception('المنتج البديل غير موجود في المخزون');
    }

    final oldValue = oldItem.unitPrice * quantity;
    final newValue = unitPrice * quantity;
    final difference = newValue - oldValue;

    // بناء قائمة العناصر الجديدة: ننقص الكمية المستبدلة من السطر المقصود
    // بموضعه (المنتج قد يتكرّر في الفاتورة بأسطر مستقلّة) ونضيف الجديد.
    var targetIndex = itemIndex ?? -1;
    if (targetIndex < 0 || targetIndex >= sale.items.length) {
      targetIndex = sale.items.indexWhere((item) =>
          (item.product.id.isNotEmpty &&
              item.product.id == oldItem.product.id) ||
          (item.product.barcode.isNotEmpty &&
              item.product.barcode == oldItem.product.barcode));
    }
    if (targetIndex < 0) {
      throw Exception('لم يُعثر على المنتج داخل الفاتورة');
    }

    final items = <SaleItem>[];
    for (int i = 0; i < sale.items.length; i++) {
      final item = sale.items[i];
      if (i != targetIndex) {
        items.add(item);
        continue;
      }
      final remaining = item.quantity - quantity;
      if (remaining > 0) {
        items.add(SaleItem(
            product: item.product,
            quantity: remaining,
            unitPrice: item.unitPrice));
      }
    }
    items.add(SaleItem(
        product: newProduct, quantity: quantity, unitPrice: unitPrice));

    final batch = _firestore.batch();

    batch.update(_sales.doc(sale.id), {
      'items': items.map((x) => x.toMap()).toList(),
      'totalAmount': sale.totalAmount + difference,
    });

    // المنتج القديم يعود إلى الرفّ، والجديد يخرج منه.
    if (oldRef != null) {
      batch.update(oldRef, {'quantity': FieldValue.increment(quantity)});
    }
    batch.update(newRef, {'quantity': FieldValue.increment(-quantity)});

    // فرق السعر في الصندوق — لا نسجّل شيئاً إن تساوى السعران.
    if (difference.abs() > 0.009) {
      final label = '${oldItem.product.name} ← ${newProduct.name}';
      batch.set(_cashbox.doc(const Uuid().v4()), {
        // الفرق السالب إرجاع لا مصروف — لئلا يُنقص الأرباح مرّتين.
        'type': difference > 0 ? 'Income' : kRefundType,
        'amount': difference.abs(),
        'note': 'فرق استبدال ($label) — فاتورة '
            '${sale.id.length >= 8 ? sale.id.substring(0, 8).toUpperCase() : sale.id}',
        'timestamp': DateTime.now().toIso8601String(),
        'userId': currentUserId,
        'saleId': sale.id,
      });
    }

    await batch.commit();
  }

  Future<void> deleteSale(String saleId) async {
    await _sales.doc(saleId).delete();
  }

  /// Deletes all sales older than [beforeDate]. Returns count of deleted records.
  Future<int> deleteOldSales(DateTime beforeDate) async {
    final snapshot = await _sales
        .where('timestamp', isLessThan: beforeDate.toIso8601String())
        .get();
    if (snapshot.docs.isEmpty) return 0;

    int deleted = 0;
    const batchSize = 400;
    for (int i = 0; i < snapshot.docs.length; i += batchSize) {
      final batch = _firestore.batch();
      final chunk = snapshot.docs.skip(i).take(batchSize);
      for (final doc in chunk) {
        batch.delete(doc.reference);
      }
      await batch.commit();
      deleted += chunk.length;
    }
    return deleted;
  }
}
