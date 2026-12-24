import 'package:cloud_firestore/cloud_firestore.dart';

import '../../sales/domain/models/sale_model.dart';

/// القراءة من ذاكرة الجهاز أولاً: المخزون محمّل أصلاً، فلا ينتظر البائع الشبكة.
Future<DocumentSnapshot?> _read(DocumentReference ref) async {
  try {
    final cached = await ref.get(const GetOptions(source: Source.cache));
    if (cached.exists) return cached;
  } catch (_) {
    // ليس في ذاكرة الجهاز.
  }
  final doc = await ref.get();
  return doc.exists ? doc : null;
}

/// مرجع كل منتج في المخزون ومجموع قطعه في [items].
///
/// [mustHave]: يرمي إن غاب منتج أو لم تكفِ كميته. وإلّا يُتجاهل المنتج
/// المحذوف (إرجاع بضاعة منتج لم يعد موجوداً).
Future<Map<DocumentReference, int>> resolveStock(
  CollectionReference products,
  List<SaleItem> items, {
  required bool mustHave,
}) async {
  final wanted = <DocumentReference, int>{};
  final found = <DocumentReference, DocumentSnapshot>{};
  for (final item in items) {
    DocumentSnapshot? doc;
    if (item.product.id.isNotEmpty) {
      doc = await _read(products.doc(item.product.id));
    }
    if (doc == null && item.product.barcode.isNotEmpty) {
      final query = await products
          .where('barcode', isEqualTo: item.product.barcode)
          .limit(1)
          .get();
      if (query.docs.isNotEmpty) doc = query.docs.first;
    }
    if (doc == null) {
      if (mustHave) {
        throw Exception('المنتج غير موجود في المخزون: ${item.product.name}');
      }
      continue;
    }
    found[doc.reference] = doc;
    wanted[doc.reference] = (wanted[doc.reference] ?? 0) + item.quantity;
  }
  if (mustHave) {
    for (final entry in wanted.entries) {
      final data = found[entry.key]!.data() as Map<String, dynamic>? ?? {};
      final have = (data['quantity'] ?? 0) as num;
      if (have < entry.value) {
        throw Exception('الكمية غير كافية للمنتج: ${data['name']}. '
            'المتوفر: $have، المطلوب: ${entry.value}');
      }
    }
  }
  return wanted;
}
