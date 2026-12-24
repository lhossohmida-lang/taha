import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../cashbox/domain/models/cash_transaction_model.dart';
import '../../../sales/domain/models/sale_model.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../cashbox/presentation/providers/cashbox_provider.dart';
import '../../../credit/presentation/providers/credit_provider.dart';
import '../../../inventory/presentation/providers/inventory_provider.dart';
import '../../../reservations/domain/models/reservation_model.dart';
import '../../../reservations/domain/reservation_math.dart';
import '../../../reservations/presentation/providers/reservation_provider.dart';
import '../../../sales/data/held_cart_repository.dart';
import '../../domain/report_math.dart';

export '../../domain/report_math.dart' show kRefundType;

// Date range state using Notifier (Riverpod 3.x compatible)
class DateRangeNotifier extends Notifier<DateTime> {
  final DateTime Function() _initialValue;

  DateRangeNotifier(this._initialValue);

  @override
  DateTime build() => _initialValue();

  void setDate(DateTime date) => state = date;
}

final reportStartDateProvider = NotifierProvider<DateRangeNotifier, DateTime>(() {
  return DateRangeNotifier(() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  });
});

final reportEndDateProvider = NotifierProvider<DateRangeNotifier, DateTime>(() {
  return DateRangeNotifier(() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day, 23, 59, 59);
  });
});

// All sales - unfiltered stream (store-scoped)
final salesReportsProvider = StreamProvider<List<Sale>>((ref) {
  final storeId = ref.watch(storeIdProvider);
  if (storeId == null || storeId.isEmpty) return Stream.value([]);

  return FirebaseFirestore.instance
      .collection('stores')
      .doc(storeId)
      .collection('sales')
      .orderBy('timestamp', descending: true)
      .snapshots()
      .map((snapshot) => snapshot.docs.map((doc) => Sale.fromFirestore(doc)).toList());
});

// Filtered sales based on date range
final filteredSalesProvider = Provider<List<Sale>>((ref) {
  final sales = ref.watch(salesReportsProvider).value ?? [];
  final start = ref.watch(reportStartDateProvider);
  final end = ref.watch(reportEndDateProvider);
  return sales.where((sale) =>
      sale.timestamp.isAfter(start.subtract(const Duration(seconds: 1))) &&
      sale.timestamp.isBefore(end.add(const Duration(seconds: 1)))).toList();
});

/// كل حركات الصندوق خاماً — فيها حقول الكريدي والإرجاع.
final cashRawProvider = StreamProvider<List<Map<String, dynamic>>>((ref) {
  final storeId = ref.watch(storeIdProvider);
  if (storeId == null || storeId.isEmpty) return Stream.value(const []);
  return FirebaseFirestore.instance
      .collection('stores')
      .doc(storeId)
      .collection('cashbox_transactions')
      .snapshots()
      .map((s) => s.docs.map((d) => d.data()).toList());
});

/// مداخيل وتكلفة الفترة: المال المقبوض فعلاً (انظر [computeTotals]).
final reportTotalsProvider = Provider<ReportTotals>((ref) {
  return computeTotals(
    sales: ref.watch(salesReportsProvider).value ?? const [],
    cash: ref.watch(cashRawProvider).value ?? const [],
    start: ref.watch(reportStartDateProvider),
    end: ref.watch(reportEndDateProvider),
  );
});

/// لاروسات: ما قُبض فعلاً في الفترة.
final filteredSalesTotalProvider =
    Provider<double>((ref) => ref.watch(reportTotalsProvider).revenue);

// For compatibility
final todaySalesTotalProvider = Provider<double>((ref) {
  return ref.watch(filteredSalesTotalProvider);
});

/// الفائدة الخام = المداخيل − تكلفة ما قابلها (التخفيض محسوب ضمنها).
final filteredProfitProvider =
    Provider<double>((ref) => ref.watch(reportTotalsProvider).profit);

/// رأس المال المُباع.
final filteredSoldCapitalProvider =
    Provider<double>((ref) => ref.watch(reportTotalsProvider).cost);

/// دفعات الكريدي والفارسمون المقبوضة في الفترة، لعرضها في السجل.
final filteredCollectionsProvider =
    StreamProvider<List<CashTransaction>>((ref) {
  final storeId = ref.watch(storeIdProvider);
  if (storeId == null || storeId.isEmpty) {
    return Stream.value(const <CashTransaction>[]);
  }
  final start = ref.watch(reportStartDateProvider);
  final end = ref.watch(reportEndDateProvider);

  return FirebaseFirestore.instance
      .collection('stores')
      .doc(storeId)
      .collection('cashbox_transactions')
      .snapshots()
      .map((snapshot) => [
            for (final doc in snapshot.docs)
              if (isCreditCollection(doc.data()) ||
                  isReservationPayment(doc.data()))
                CashTransaction.fromFirestore(doc),
          ]
            ..removeWhere((tx) =>
                tx.timestamp.isBefore(start) || tx.timestamp.isAfter(end)));
});

/// نوع الحركة المخصّص لسحب الأرباح عند إغلاق الصندوق.
///
/// مفصول عن باقي السحوبات عمداً: سحب الأرباح ليس مصروفاً على المحل، بل
/// أخذ صاحب المحل ربحه. خلطه بالمصاريف كان يُنقص «الفائدة بعد المصاريف»
/// مرّتين — مرّة كربح مسحوب ومرّة كأنه مصروف.
const String kProfitWithdrawalType = 'ProfitWithdrawal';

/// كل المصاريف والسحوبات من صندوق النقود داخل الفترة.
///
/// يشمل المصاريف والسحوبات والرواتب — ولا يشمل سحب الأرباح عند إغلاق
/// الصندوق، فذاك له حسابه المستقل.
final filteredExpensesProvider = StreamProvider<double>((ref) {
  final storeId = ref.watch(storeIdProvider);
  if (storeId == null || storeId.isEmpty) return Stream.value(0.0);

  final start = ref.watch(reportStartDateProvider);
  final end = ref.watch(reportEndDateProvider);

  return FirebaseFirestore.instance
      .collection('stores')
      .doc(storeId)
      .collection('cashbox_transactions')
      .snapshots()
      .map((snapshot) {
    double total = 0;
    for (final doc in snapshot.docs) {
      final data = doc.data();
      final type = data['type'] as String? ?? '';
      // كل ما ليس دخلاً يُعتبر خروجاً من الصندوق.
      if (type == 'Income' || type == 'Initial') continue;
      // سحب الأرباح ليس مصروفاً — يُحسب وحده.
      if (isProfitWithdrawal(type, data['note'])) continue;
      // وكذلك إرجاع منتج: إلغاء بيع لا مصروف.
      if (isRefund(type, data['note'])) continue;

      final rawDate = data['timestamp'];
      final date = rawDate is String ? DateTime.tryParse(rawDate) : null;
      if (date == null) continue;
      if (date.isBefore(start) || date.isAfter(end)) continue;

      total += (data['amount'] ?? 0).toDouble();
    }
    return total;
  });
});

/// هل هذه الحركة سحب أرباح؟
///
/// نتعرّف عليها بالنوع الجديد، وأيضاً بالملاحظة للحركات القديمة التي
/// سُجّلت قبل فصل النوع، حتى لا تبقى محسوبة ضمن المصاريف.
/// هل هذه الحركة إرجاع منتج؟
///
/// نتعرّف عليها بالنوع الجديد وبالملاحظة للحركات القديمة التي سُجّلت
/// كمصروف قبل فصل النوع، فلا تبقى تُنقص الأرباح ظلماً.
bool isRefund(String type, Object? note) {
  if (type == kRefundType) return true;
  final text = (note as String?) ?? '';
  return text.contains('إرجاع منتج') || text.contains('فرق استبدال');
}

bool isProfitWithdrawal(String type, Object? note) {
  if (type == kProfitWithdrawalType) return true;
  final text = (note as String?) ?? '';
  return text.contains('إغلاق الصندوق') || text.contains('سحب أرباح');
}

/// إرجاعات المنتجات داخل الفترة — منفصلة عن المصاريف.
final refundsProvider = StreamProvider<double>((ref) {
  final storeId = ref.watch(storeIdProvider);
  if (storeId == null || storeId.isEmpty) return Stream.value(0.0);

  final start = ref.watch(reportStartDateProvider);
  final end = ref.watch(reportEndDateProvider);

  return FirebaseFirestore.instance
      .collection('stores')
      .doc(storeId)
      .collection('cashbox_transactions')
      .snapshots()
      .map((snapshot) {
    double total = 0;
    for (final doc in snapshot.docs) {
      final data = doc.data();
      final type = data['type'] as String? ?? '';
      if (type == 'Income' || type == 'Initial') continue;
      if (!isRefund(type, data['note'])) continue;

      final rawDate = data['timestamp'];
      final date = rawDate is String ? DateTime.tryParse(rawDate) : null;
      if (date == null) continue;
      if (date.isBefore(start) || date.isAfter(end)) continue;

      total += (data['amount'] ?? 0).toDouble();
    }
    return total;
  });
});

/// سحب الأرباح داخل الفترة — منفصل تماماً عن المصاريف.
final profitWithdrawalsProvider = StreamProvider<double>((ref) {
  final storeId = ref.watch(storeIdProvider);
  if (storeId == null || storeId.isEmpty) return Stream.value(0.0);

  final start = ref.watch(reportStartDateProvider);
  final end = ref.watch(reportEndDateProvider);

  return FirebaseFirestore.instance
      .collection('stores')
      .doc(storeId)
      .collection('cashbox_transactions')
      .snapshots()
      .map((snapshot) {
    double total = 0;
    for (final doc in snapshot.docs) {
      final data = doc.data();
      final type = data['type'] as String? ?? '';
      if (type == 'Income' || type == 'Initial') continue;
      if (!isProfitWithdrawal(type, data['note'])) continue;

      final rawDate = data['timestamp'];
      final date = rawDate is String ? DateTime.tryParse(rawDate) : null;
      if (date == null) continue;
      if (date.isBefore(start) || date.isAfter(end)) continue;

      total += (data['amount'] ?? 0).toDouble();
    }
    return total;
  });
});

/// الفائدة الصافية = الفائدة الخام − كل المصاريف والسحوبات في نفس الفترة.
final netProfitProvider = Provider<double>((ref) {
  final gross = ref.watch(filteredProfitProvider);
  final expenses = ref.watch(filteredExpensesProvider).value ?? 0.0;
  return gross - expenses;
});


/// لروسات بعد المصاريف = مبيعات الفترة − كل ما خرج من الصندوق فيها.
final netRevenueProvider = Provider<double>((ref) {
  final revenue = ref.watch(filteredSalesTotalProvider);
  final expenses = ref.watch(filteredExpensesProvider).value ?? 0.0;
  return revenue - expenses;
});


/// السحوبات والمصاريف داخل الفترة، كسجلّات كاملة لا كمجموع.
///
/// تُعرض في سجل التقارير جنباً إلى جنب مع الفواتير، لأن صاحب المحل يريد
/// رؤية أين ذهب المال لا الرقم الإجمالي فقط.
final filteredWithdrawalsProvider = StreamProvider<List<CashTransaction>>((ref) {
  final storeId = ref.watch(storeIdProvider);
  if (storeId == null || storeId.isEmpty) {
    return Stream.value(const <CashTransaction>[]);
  }

  final start = ref.watch(reportStartDateProvider);
  final end = ref.watch(reportEndDateProvider);

  return FirebaseFirestore.instance
      .collection('stores')
      .doc(storeId)
      .collection('cashbox_transactions')
      .snapshots()
      .map((snapshot) {
    final list = <CashTransaction>[];
    for (final doc in snapshot.docs) {
      final tx = CashTransaction.fromFirestore(doc);
      // الدخل ليس سحباً، وحركات البيع لها فواتيرها الخاصة في السجل.
      if (tx.type == 'Income' || tx.type == 'Initial') continue;
      if (tx.amount == 0) continue;
      if (tx.timestamp.isBefore(start) || tx.timestamp.isAfter(end)) continue;
      list.add(tx);
    }
    list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return list;
  });
});

/// عنصر واحد في سجل التقارير: إمّا فاتورة بيع أو سحب من الصندوق.
class LedgerEntry {
  final Sale? sale;
  final CashTransaction? withdrawal;

  const LedgerEntry.forSale(this.sale) : withdrawal = null;
  const LedgerEntry.forWithdrawal(this.withdrawal) : sale = null;

  bool get isSale => sale != null;

  DateTime get at => sale?.timestamp ?? withdrawal!.timestamp;
}

/// السجل الموحّد: الفواتير والسحوبات معاً مرتّبة من الأحدث إلى الأقدم.
final ledgerProvider = Provider<List<LedgerEntry>>((ref) {
  final sales = ref.watch(filteredSalesProvider);
  final withdrawals = ref.watch(filteredWithdrawalsProvider).value ?? const [];

  final entries = <LedgerEntry>[
    ...sales.map(LedgerEntry.forSale),
    ...withdrawals.map(LedgerEntry.forWithdrawal),
    ...(ref.watch(filteredCollectionsProvider).value ?? const [])
        .map(LedgerEntry.forWithdrawal),
  ]..sort((a, b) => b.at.compareTo(a.at));

  return entries;
});


/// فواتير عامل واحد: كل ما باعه، من الأحدث إلى الأقدم، بلا حصر بفترة.
///
/// تُعرض في بطاقة حسابه لمعرفة ما باعه فعلاً لا كم سحب فقط.
final employeeSalesProvider =
    Provider.family<List<Sale>, String>((ref, employeeUid) {
  final sales = ref.watch(salesReportsProvider).value ?? const <Sale>[];
  final list = sales.where((s) => s.cashierId == employeeUid).toList()
    ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
  return list;
});

/// قيمة المخزون بسعر البيع (لا بسعر الشراء) — أساس حساب الزكاة.
final inventoryRetailValueProvider = Provider<double>((ref) {
  final products = ref.watch(inventoryProvider).value ?? const [];
  return products.fold<double>(
      0.0, (sum, p) => sum + (p.sellPrice * p.quantity));
});

/// ديون الزبائن المتوقّع سدادها (ما تبقّى على حسابات الكريدي).
final receivablesProvider = Provider<double>((ref) {
  final accounts = ref.watch(creditAccountsProvider).value ?? const [];
  return accounts.fold<double>(0.0, (sum, a) => sum + a.remainingAmount);
});

/// قيمة المخزون الخاص بسعر البيع — يدخل في الزكاة وإن خرج من رأس المال.
///
/// المخزون الخاص مستثنى من رأس المال لأنه بضاعة موضوعة جانباً، لكنه ملك
/// صاحب المحل ومال زكوي، فلا يجوز إسقاطه من الوعاء.
final specialStockRetailValueProvider = Provider<double>((ref) {
  final products = ref.watch(specialStockProvider).value ?? const [];
  return products.fold<double>(
      0.0, (sum, p) => sum + (p.sellPrice * p.quantity));
});

/// قيمة المخزون الإلكتروني بسعر البيع — يدخل في الزكاة كذلك.
final onlineStockRetailValueProvider = Provider<double>((ref) {
  final products = ref.watch(onlineStockProvider).value ?? const [];
  return products.fold<double>(
      0.0, (sum, p) => sum + (p.sellPrice * p.quantity));
});

/// حجوزات نشطة خرجت بضاعتها من المخزون.
final _openReservationsProvider = Provider<List<Reservation>>((ref) => [
      for (final r in ref.watch(reservationsProvider).value ??
          const <Reservation>[])
        if (r.isActive && r.stockTaken) r,
    ]);

final _heldOutProvider = Provider<List<HeldCart>>((ref) => [
      for (final h in ref.watch(heldCartsProvider).value ?? const <HeldCart>[])
        if (h.stockTaken) h,
    ]);

/// بضاعة خرجت من المخزون ولم تُسلَّم: الفارسمون (بسعر الشراء).
final reservedStockCapitalProvider = Provider<double>((ref) => ref
    .watch(_openReservationsProvider)
    .fold<double>(0, (a, r) => a + reservationCost(r.items)));

/// بضاعة السلال المعلّقة (بسعر الشراء).
final heldStockCapitalProvider = Provider<double>((ref) => ref
    .watch(_heldOutProvider)
    .fold<double>(0, (a, h) => a + reservationCost(h.items)));

/// ما بقي على أصحاب الفارسمون، وثمن بضاعة السلال المعلّقة: مال زكوي وإن
/// خرجت بضاعته من المخزون (المدفوع منه في الصندوق أصلاً).
final reservedForZakatProvider = Provider<double>((ref) =>
    ref
        .watch(_openReservationsProvider)
        .fold<double>(0, (a, r) => a + r.remainingAmount) +
    ref.watch(_heldOutProvider).fold<double>(0, (a, h) => a + h.total));

/// وعاء الزكاة = المخزون العادي + الخاص + الإلكتروني (بسعر البيع)
///                + نقود الصندوق + كريديات الزبائن.
final zakatBaseProvider = Provider<double>((ref) {
  return ref.watch(inventoryRetailValueProvider) +
      ref.watch(specialStockRetailValueProvider) +
      ref.watch(onlineStockRetailValueProvider) +
      ref.watch(cashboxBalanceProvider) +
      ref.watch(receivablesProvider) +
      ref.watch(reservedForZakatProvider);
});

/// رأس المال في المخزون العادي (بسعر الشراء).
final normalStockCapitalProvider = Provider<double>((ref) {
  final products = ref.watch(inventoryProvider).value ?? const [];
  return products.fold<double>(
      0.0, (sum, p) => sum + (p.purchasePrice * p.quantity));
});

/// مقدار الزكاة = الوعاء × 2.5٪.
final zakatProvider = Provider<double>((ref) => ref.watch(zakatBaseProvider) * 0.025);
