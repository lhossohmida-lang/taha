import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/models/reservation_model.dart';
import '../domain/reservation_math.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../../inventory/data/stock_moves.dart';
import '../../reports/domain/report_math.dart' show kRefundType;
import 'package:uuid/uuid.dart';

final reservationRepositoryProvider = Provider<ReservationRepository>((ref) {
  final storeId = ref.watch(storeIdProvider);
  return ReservationRepository(FirebaseFirestore.instance, storeId: storeId ?? '');
});

/// الفارسمون (حجز بالدفعات).
///
/// * البضاعة تخرج من المخزون لحظة الحجز، وتعود إن أُلغي.
/// * كل دفعة حركة في الصندوق تحمل `costPart`: ما يذهب منها إلى رأس المال
///   (حتى يُغطّى سعر الشراء)، والباقي فائدة. انظر `computeTotals`.
/// * الفاتورة تُكتب عند التسليم بعلامة `reservationPaid` فلا يُحسب مالها
///   مرّة ثانية.
class ReservationRepository {
  final FirebaseFirestore _firestore;
  final String storeId;

  ReservationRepository(this._firestore, {required this.storeId});

  static const _cent = 0.009;

  DocumentReference get _storeDoc =>
      _firestore.collection('stores').doc(storeId);

  CollectionReference get _reservations => _storeDoc.collection('reservations');
  CollectionReference get _products => _storeDoc.collection('products');
  CollectionReference get _cashbox => _storeDoc.collection('cashbox_transactions');
  CollectionReference get _sales => _storeDoc.collection('sales');

  Stream<List<Reservation>> watchReservations() {
    return _reservations
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs.map((doc) => Reservation.fromFirestore(doc)).toList());
  }

  Map<String, dynamic> _paymentTx(
    Reservation r, {
    required double amount,
    required double costPart,
    required String note,
    required DateTime at,
    required String userId,
  }) =>
      {
        'type': 'Income',
        'amount': amount,
        'note': '$note: ${r.customerName}',
        'timestamp': at.toIso8601String(),
        'userId': userId,
        'reservationId': r.id,
        // معرّف فاتورته بعد التسليم هو نفسه: حذفها يحذف دفعاتها.
        'saleId': r.id,
        'costPart': costPart,
      };

  /// يتحقّق من الكميات ويجهّز كتابة الحجز (السجلّ + إخراج البضاعة + العربون).
  ///
  /// التحقّق منفصل عن الكتابة ليُعرف النقص قبل طباعة الوصل وإرسال الرسالة.
  Future<WriteBatch> prepareReservation(Reservation r,
      {required String userId}) async {
    final stock = await resolveStock(_products, r.items, mustHave: true);
    final deposit = r.depositAmount;
    final part = capitalPart(
        cost: reservationCost(r.items), capitalPaid: 0, amount: deposit);
    final paymentId = const Uuid().v4();

    final batch = _firestore.batch();
    batch.set(_reservations.doc(r.id), {
      ...r.toMap(),
      'paidAmount': deposit,
      'capitalPaid': part,
      'payments': [
        if (deposit > 0)
          ReservationPayment(id: paymentId, amount: deposit, at: r.createdAt)
              .toMap(),
      ],
      'stockTaken': true,
    });
    for (final e in stock.entries) {
      batch.update(e.key, {'quantity': FieldValue.increment(-e.value)});
    }
    if (deposit > 0) {
      batch.set(
        _cashbox.doc(paymentId),
        _paymentTx(r,
            amount: deposit,
            costPart: part,
            note: 'عربون فارسمون',
            at: r.createdAt,
            userId: userId),
      );
    }
    return batch;
  }

  /// يُدخل حجزاً قديماً في النظام الجديد: تخرج بضاعته من المخزون ويُربط
  /// عربونه به. لا يفعل شيئاً إن كان فيه أصلاً.
  Future<void> takeStock(Reservation r, {bool checkQuantity = true}) async {
    if (r.stockTaken || !r.isActive) return;
    final stock =
        await resolveStock(_products, r.items, mustHave: checkQuantity);

    // حركة العربون القديمة تحمل لحظة الحجز نفسها.
    final deposits = await _cashbox
        .where('timestamp', isEqualTo: r.createdAt.toIso8601String())
        .get();
    DocumentReference? depositRef;
    for (final d in deposits.docs) {
      final note = '${(d.data() as Map<String, dynamic>)['note'] ?? ''}';
      if (note.startsWith('عربون فارسمون')) depositRef = d.reference;
    }

    await _firestore.runTransaction((tx) async {
      final ref = _reservations.doc(r.id);
      final now = Reservation.fromFirestore(await tx.get(ref));
      if (now.stockTaken || !now.isActive) return;
      final paid = now.depositAmount;
      final part = capitalPart(
          cost: reservationCost(now.items), capitalPaid: 0, amount: paid);

      for (final e in stock.entries) {
        tx.update(e.key, {'quantity': FieldValue.increment(-e.value)});
      }
      final paymentId = depositRef?.id ?? const Uuid().v4();
      if (depositRef != null) {
        tx.update(depositRef, {
          'reservationId': now.id,
          'saleId': now.id,
          'costPart': part,
        });
      } else if (paid > 0) {
        // حركته مُسحت من الصندوق: نحسبه في التقارير دون نقود جديدة.
        tx.set(_cashbox.doc(paymentId), {
          'type': 'Income',
          'amount': 0.0,
          'note': 'عربون فارسمون قديم: ${now.customerName}',
          'timestamp': now.createdAt.toIso8601String(),
          'userId': '',
          'saleId': now.id,
          'adjRevenue': paid,
          'adjCost': part,
        });
      }
      tx.update(ref, {
        'stockTaken': true,
        'paidAmount': paid,
        'capitalPaid': part,
        'payments': [
          if (paid > 0)
            ReservationPayment(id: paymentId, amount: paid, at: now.createdAt)
                .toMap(),
        ],
      });
    });
  }

  /// يسجّل دفعة. [deliver] = تسليم البضاعة معها (يجب أن تكمل الباقي).
  /// يرجع الباقي بعدها ومعرّف الدفعة.
  Future<({double remaining, String paymentId})> pay(
    Reservation r,
    double amount, {
    bool deliver = false,
    required String userId,
  }) async {
    await takeStock(r);
    final paymentId = const Uuid().v4();
    final at = DateTime.now();

    final remaining = await _firestore.runTransaction<double>((tx) async {
      final ref = _reservations.doc(r.id);
      final snap = await tx.get(ref);
      if (!snap.exists) throw Exception('الحجز غير موجود');
      final now = Reservation.fromFirestore(snap);
      if (!now.isActive) throw Exception('هذا الحجز لم يعد نشطاً');
      if (amount < 0 || (amount <= 0 && !deliver)) {
        throw Exception('المبلغ غير صحيح');
      }
      final left = now.remainingAmount - amount;
      if (left < -_cent) {
        throw Exception(
            'المبلغ أكبر من الباقي (${now.remainingAmount.toStringAsFixed(2)} د.ج)');
      }
      if (deliver && left > _cent) {
        throw Exception('تغيّر الباقي من جهاز آخر — أعد المحاولة');
      }

      final split = paymentSplit(
        cost: reservationCost(now.items),
        capitalPaid: now.capitalPaid,
        amount: amount,
        last: deliver,
      );

      if (amount > 0) {
        tx.set(
          _cashbox.doc(paymentId),
          _paymentTx(now,
              amount: amount,
              costPart: split,
              note: deliver ? 'إكمال دفع فارسمون' : 'دفعة فارسمون',
              at: at,
              userId: userId),
        );
      } else if (split > _cent) {
        tx.set(_cashbox.doc(paymentId), {
          'type': 'Income',
          'amount': 0.0,
          'note': 'تسليم فارسمون: ${now.customerName}',
          'timestamp': at.toIso8601String(),
          'userId': userId,
          'saleId': now.id,
          'adjRevenue': 0.0,
          'adjCost': split,
        });
      }

      tx.update(ref, {
        'paidAmount': now.paidAmount + amount,
        'capitalPaid': now.capitalPaid + split,
        if (amount > 0)
          'payments': [
            ...now.payments.map((p) => p.toMap()),
            ReservationPayment(id: paymentId, amount: amount, at: at).toMap(),
          ],
        if (deliver) 'status': 'completed',
      });

      if (deliver) {
        // الفاتورة تظهر في سجل المبيعات (لاروسات)، ومالها حُسب بالدفعات.
        tx.set(_sales.doc(now.id), {
          'items': now.items.map((x) => x.toMap()).toList(),
          'totalAmount': now.totalAmount,
          'discount': 0.0,
          'tax': 0.0,
          'paymentMethod': 'فارسمون',
          'timestamp': at.toIso8601String(),
          'cashierId': userId,
          'customerId': now.customerId,
          'customerName': now.customerName,
          'customerIsVip': now.customerIsVip,
          'reservationPaid': true,
          'stockV': 2,
        });
      }
      return left < 0 ? 0.0 : left;
    });
    return (remaining: remaining, paymentId: paymentId);
  }

  /// إلغاء الحجز: تعود البضاعة إلى المخزون.
  ///
  /// [refund] = يُردّ المدفوع للزبونة. وإلّا يبقى للمحل، وبما أن البضاعة
  /// رجعت فهو فائدة كلّه.
  Future<void> cancelReservation(Reservation r,
      {required bool refund, required String userId}) async {
    await takeStock(r, checkQuantity: false);
    final stock = await resolveStock(_products, r.items, mustHave: false);

    await _firestore.runTransaction((tx) async {
      final ref = _reservations.doc(r.id);
      final snap = await tx.get(ref);
      if (!snap.exists) throw Exception('الحجز غير موجود');
      final now = Reservation.fromFirestore(snap);
      if (!now.isActive) throw Exception('هذا الحجز لم يعد نشطاً');

      for (final e in stock.entries) {
        tx.update(e.key, {'quantity': FieldValue.increment(e.value)});
      }
      tx.update(ref, {'status': 'cancelled'});
      if (now.paidAmount > 0) {
        tx.set(_cashbox.doc(const Uuid().v4()), {
          'type': kRefundType,
          'amount': refund ? now.paidAmount : 0.0,
          'note': refund
              ? 'إلغاء فارسمون وردّ المال: ${now.customerName}'
              : 'إلغاء فارسمون والعربون للمحل: ${now.customerName}',
          'timestamp': DateTime.now().toIso8601String(),
          'userId': userId,
          'adjRevenue': refund ? -now.paidAmount : 0.0,
          'adjCost': -now.capitalPaid,
        });
      }
    });
  }

  /// يحذف السجلّ فقط (لحجز سُلّم أو أُلغي).
  Future<void> deleteReservation(String id) async {
    await _reservations.doc(id).delete();
  }
}
