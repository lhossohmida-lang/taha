import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/presentation/providers/auth_provider.dart';
import '../../features/sales/domain/models/sale_model.dart';

/// أين يذهب من مسح وصلاً.
enum ReceiptKind { reservation, credit, sale }

class ReceiptHit {
  const ReceiptHit(this.kind, this.id);

  final ReceiptKind kind;

  /// معرّف الفاتورة، وهو نفسه معرّف الحجز في الفارسمون.
  final String id;

  String get route => switch (kind) {
        ReceiptKind.reservation => '/reservations',
        ReceiptKind.credit => '/credit',
        ReceiptKind.sale => '/sales', // المرتجعات تُفتح من نقطة البيع.
      };
}

ReceiptHit hitFromSale(String id, Map<String, dynamic> data) {
  final method = data['paymentMethod'];
  // حجز اكتمل صار فاتورة بنفس المعرّف: يبقى مكانه خانة الفارسمون.
  if (method == 'فارسمون') return ReceiptHit(ReceiptKind.reservation, id);
  final account = data['creditAccountId'];
  if (method == 'كريدي' || (account is String && account.isNotEmpty)) {
    return ReceiptHit(ReceiptKind.credit, id);
  }
  return ReceiptHit(ReceiptKind.sale, id);
}

/// يبحث عن فاتورة أو حجز يبدأ معرّفه بـ [prefix].
///
/// الذاكرة المحلية أولاً (فوري ويعمل بلا شبكة)، ثم الخادم لما أُنشئ على
/// جهاز آخر ولم يصل بعد.
Future<ReceiptHit?> findReceipt(String storeId, String prefix) async {
  final store = FirebaseFirestore.instance.collection('stores').doc(storeId);

  Future<QueryDocumentSnapshot<Map<String, dynamic>>?> first(
      String collection, Source source) async {
    try {
      final result = await store
          .collection(collection)
          .orderBy(FieldPath.documentId)
          .startAt([prefix])
          .endAt(['$prefix'])
          .limit(1)
          .get(GetOptions(source: source));
      return result.docs.isEmpty ? null : result.docs.first;
    } on FirebaseException {
      if (source == Source.cache) return null;
      rethrow;
    }
  }

  for (final source in [Source.cache, Source.serverAndCache]) {
    final sale = await first('sales', source);
    if (sale != null) return hitFromSale(sale.id, sale.data());
    final reservation = await first('reservations', source);
    if (reservation != null) {
      return ReceiptHit(ReceiptKind.reservation, reservation.id);
    }
  }
  return null;
}

/// فاتورة واحدة حيّة: تتحدّث بعد إرجاع منتج منها.
final saleByIdProvider = StreamProvider.family<Sale?, String>((ref, id) {
  final storeId = ref.watch(storeIdProvider);
  if (storeId == null || storeId.isEmpty) return Stream.value(null);
  return FirebaseFirestore.instance
      .collection('stores')
      .doc(storeId)
      .collection('sales')
      .doc(id)
      .snapshots()
      .map((doc) => doc.exists ? Sale.fromFirestore(doc) : null);
});
