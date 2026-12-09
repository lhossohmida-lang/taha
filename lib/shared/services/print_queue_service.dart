import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../features/auth/presentation/providers/auth_provider.dart';
import '../../features/inventory/domain/models/product_model.dart';
import '../../features/inventory/utils/print_helper.dart';
import '../../features/orders/domain/models/order_model.dart';
import '../../features/orders/utils/order_label_service.dart';
import '../../features/sales/data/pos_sync_service.dart' show posDeviceId;
import '../../features/sales/domain/models/sale_model.dart';
import '../../features/settings/data/settings_repository.dart';
import '../utils/receipt_service.dart';
import 'slip.dart';
import '../../features/settings/data/print_design_repository.dart';
import '../../features/reservations/domain/models/reservation_model.dart';

/// أنواع أوامر الطباعة التي يمكن إرسالها إلى حاسوب المحل.
class PrintJobKind {
  static const receipt = 'receipt';
  static const ticket = 'ticket';
  static const orderLabel = 'orderLabel';

  /// وصل استبدال أو إرجاع: بياناته داخل الأمر نفسه (`payload`).
  static const slip = 'slip';
}

/// طابور الطباعة المشترك: الهاتف يُرسل أمراً، والحاسوب الموصول بالطابعة
/// يلتقطه ويطبعه.
///
/// لا نُرسل ملف PDF جاهزاً — نُرسل نوع الأمر ومعرّف المستند فقط، والحاسوب
/// يبني الملف من قاعدة البيانات بإعداداته وطابعته هو. هذا يتجنّب حدّ حجم
/// مستندات Firestore ويضمن أن المقاسات تتبع معايرة الحاسوب لا الهاتف.
class PrintQueueService {
  final FirebaseFirestore _firestore;
  final String storeId;

  PrintQueueService(this._firestore, {required this.storeId});

  CollectionReference<Map<String, dynamic>> get _jobs =>
      _firestore.collection('stores').doc(storeId).collection('print_jobs');

  /// أي أمر أقدم من هذا يُهمَل — حتى لا يُطبع شيء قديم عند تشغيل الحاسوب.
  static const Duration maxJobAge = Duration(minutes: 30);

  /// إرسال أمر طباعة إلى الحاسوب.
  Future<void> enqueue({
    required String kind,
    required String refId,
    int copies = 1,
    String title = '',
    String label = '',
    String createdBy = '',
    Map<String, dynamic>? payload,
  }) async {
    final id = const Uuid().v4();
    await _jobs.doc(id).set({
      'kind': kind,
      'refId': refId,
      'copies': copies,
      'title': title,
      'label': label,
      if (payload != null) 'payload': payload,
      'status': 'pending',
      'createdAt': DateTime.now().toIso8601String(),
      'createdBy': createdBy,
      'originDevice': posDeviceId,
    });
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> watchPending() =>
      _jobs.where('status', isEqualTo: 'pending').snapshots();

  /// يحجز الأمر لهذا الجهاز. يُرجع false إن سبقه جهاز آخر.
  Future<bool> claim(String jobId) async {
    try {
      return await _firestore.runTransaction<bool>((tx) async {
        final ref = _jobs.doc(jobId);
        final snap = await tx.get(ref);
        if (!snap.exists) return false;
        if ((snap.data()?['status'] ?? '') != 'pending') return false;
        tx.update(ref, {
          'status': 'printing',
          'claimedBy': posDeviceId,
          'claimedAt': DateTime.now().toIso8601String(),
        });
        return true;
      });
    } catch (e) {
      debugPrint('PrintQueue: claim failed -> $e');
      return false;
    }
  }

  Future<void> markDone(String jobId) async {
    // الأمر المطبوع يُحذف: الطابور سجلّ عمل لا سجلّ تاريخ.
    try {
      await _jobs.doc(jobId).delete();
    } catch (e) {
      debugPrint('PrintQueue: delete failed -> $e');
    }
  }

  Future<void> markFailed(String jobId, Object error) async {
    try {
      await _jobs.doc(jobId).update({
        'status': 'error',
        'error': error.toString(),
        'failedAt': DateTime.now().toIso8601String(),
      });
    } catch (e) {
      debugPrint('PrintQueue: markFailed failed -> $e');
    }
  }
}

final printQueueServiceProvider = Provider<PrintQueueService?>((ref) {
  final storeId = ref.watch(storeIdProvider);
  if (storeId == null || storeId.isEmpty) return null;
  return PrintQueueService(FirebaseFirestore.instance, storeId: storeId);
});

/// هل هذا الجهاز هو الذي يطبع؟ الحاسوب فقط — الهاتف يُرسل ولا يستقبل.
bool get isPrintHost =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.macOS);

/// العامل الذي يستمع للطابور على الحاسوب وينفّذ الطباعة.
///
/// يُشغَّل مرّة واحدة من جذر التطبيق. على الهاتف لا يفعل شيئاً.
class PrintQueueWorker {
  final Ref ref;
  StreamSubscription? _sub;
  final _inFlight = <String>{};

  PrintQueueWorker(this.ref);

  void start() {
    if (!isPrintHost) return;
    final service = ref.read(printQueueServiceProvider);
    if (service == null) return;

    _sub?.cancel();
    _sub = service.watchPending().listen(
      (snapshot) {
        for (final doc in snapshot.docs) {
          _handle(service, doc.id, doc.data());
        }
      },
      onError: (Object e) => debugPrint('PrintQueue: watch failed -> $e'),
    );
  }

  Future<void> _handle(
    PrintQueueService service,
    String jobId,
    Map<String, dynamic> data,
  ) async {
    if (_inFlight.contains(jobId)) return;

    // الأوامر التي أرسلها هذا الجهاز نفسه طُبعت محلياً فور إنشائها.
    if (data['originDevice'] == posDeviceId) return;

    final created = DateTime.tryParse(data['createdAt'] as String? ?? '');
    if (created == null ||
        DateTime.now().difference(created) > PrintQueueService.maxJobAge) {
      await service.markDone(jobId);
      return;
    }

    _inFlight.add(jobId);
    try {
      if (!await service.claim(jobId)) return;
      await _print(data);
      await service.markDone(jobId);
    } catch (e) {
      debugPrint('PrintQueue: job $jobId failed -> $e');
      await service.markFailed(jobId, e);
    } finally {
      _inFlight.remove(jobId);
    }
  }

  /// يقرأ المستند مع إعادة محاولة قصيرة.
  ///
  /// أمر الطباعة قد يصل قبل أن تُكتب الفاتورة نفسها (البيع متفائل لا ينتظر
  /// الشبكة)، فنمهله ثوانٍ بدل أن نفشل فوراً.
  Future<DocumentSnapshot<Map<String, dynamic>>> _fetch(
    DocumentReference<Map<String, dynamic>> ref, {
    int attempts = 6,
  }) async {
    for (int i = 0; i < attempts; i++) {
      final snap = await ref.get();
      if (snap.exists) return snap;
      await Future.delayed(const Duration(milliseconds: 700));
    }
    return ref.get();
  }

  Future<void> _print(Map<String, dynamic> data) async {
    final settings = ref.read(printSettingsProvider);
    final design = ref.read(printDesignProvider);
    final storeId = ref.read(storeIdProvider) ?? '';
    final store = FirebaseFirestore.instance.collection('stores').doc(storeId);

    final kind = data['kind'] as String? ?? '';
    final refId = data['refId'] as String? ?? '';
    final copies = (data['copies'] as num?)?.toInt() ?? 1;

    switch (kind) {
      case PrintJobKind.receipt:
        final title = (data['title'] as String? ?? '').trim();
        // وصل الحجز ليس فاتورة بعد: معرّفه في reservations لا في sales.
        Sale? sale;
        var extraTotals = const <MapEntry<String, String>>[];
        for (var i = 0; i < 6 && sale == null; i++) {
          if (i > 0) await Future.delayed(const Duration(milliseconds: 700));
          final doc = await store.collection('sales').doc(refId).get();
          if (doc.exists) {
            sale = Sale.fromFirestore(doc);
            break;
          }
          final held = await store.collection('reservations').doc(refId).get();
          if (held.exists) {
            final res = Reservation.fromFirestore(held);
            sale = reservationVoucher(res);
            extraTotals = [
              MapEntry('العربون المدفوع (د.ج)',
                  res.depositAmount.toStringAsFixed(2)),
              MapEntry('الباقي (د.ج)', res.remainingAmount.toStringAsFixed(2)),
            ];
          }
        }
        if (sale == null) throw Exception('الفاتورة غير موجودة: $refId');
        await ReceiptService.printReceipt(
          sale,
          settings: settings,
          title: title.isEmpty ? 'وصل بيع' : title,
          extraTotals: extraTotals,
          design: design,
        );
        break;

      case PrintJobKind.slip:
        final payload = data['payload'];
        if (payload is! Map) throw Exception('وصل بلا بيانات: $refId');
        await Slip.fromMap(Map<String, dynamic>.from(payload))
            .print(settings: settings, design: design);
        break;

      case PrintJobKind.ticket:
        final doc = await _fetch(store.collection('products').doc(refId));
        if (!doc.exists) throw Exception('المنتج غير موجود: $refId');
        await PrintHelper.printBarcodeTicket(
          Product.fromFirestore(doc),
          settings: settings,
          copies: copies,
          design: design,
        );
        break;

      case PrintJobKind.orderLabel:
        // الطلبات في publicOrders لا داخل stores — الزبونة تكتب فيها.
        final doc = await _fetch(FirebaseFirestore.instance
            .collection('publicOrders')
            .doc(storeId)
            .collection('orders')
            .doc(refId));
        if (!doc.exists) throw Exception('الطلب غير موجود: $refId');
        await OrderLabelService.printLabel(
          StoreOrder.fromFirestore(doc),
          settings: settings,
          design: design,
        );
        break;

      default:
        throw Exception('نوع طباعة غير معروف: $kind');
    }
  }

  void dispose() {
    _sub?.cancel();
    _sub = null;
  }
}

final printQueueWorkerProvider = Provider<PrintQueueWorker>((ref) {
  final worker = PrintQueueWorker(ref);
  ref.onDispose(worker.dispose);
  return worker;
});

/// وصل الحجز يُطبع من بيانات الحجز نفسه، بمعرّفه (وهو ما في الباركود).
Sale reservationVoucher(Reservation res) => Sale(
      id: res.id,
      items: res.items,
      totalAmount: res.totalAmount,
      discount: 0,
      tax: 0,
      paymentMethod: 'فارسمون',
      timestamp: res.createdAt,
      cashierId: '',
      customerId: res.customerId,
      customerName: res.customerName,
      customerIsVip: res.customerIsVip,
    );
