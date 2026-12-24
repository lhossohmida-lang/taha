import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:taha_boutique/features/sales/domain/models/sale_model.dart';

/// دفعة واحدة من ثمن الحجز.
class ReservationPayment {
  final String id;
  final double amount;
  final DateTime at;

  const ReservationPayment({
    required this.id,
    required this.amount,
    required this.at,
  });

  Map<String, dynamic> toMap() =>
      {'id': id, 'amount': amount, 'at': at.toIso8601String()};

  static ReservationPayment? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final at = DateTime.tryParse('${raw['at'] ?? ''}');
    if (at == null) return null;
    return ReservationPayment(
      id: '${raw['id'] ?? ''}',
      amount: (raw['amount'] as num? ?? 0).toDouble(),
      at: at,
    );
  }
}

class Reservation {
  final String id;
  final String customerName;
  final String phoneNumber;
  final List<SaleItem> items;

  /// أول دفعة عند الحجز.
  final double depositAmount;
  final double totalAmount;
  final String status; // 'active', 'completed', 'cancelled'
  final DateTime createdAt;
  final String notes;

  /// معرّف الزبون في خانة الزبائن (إن كان مسجّلاً).
  final String customerId;
  final bool customerIsVip;

  /// مجموع ما دُفع حتى الآن (العربون وكل الدفعات بعده).
  final double paidAmount;

  /// ما ذهب من المدفوع إلى رأس المال (يُملأ حتى سعر الشراء).
  final double capitalPaid;

  final List<ReservationPayment> payments;

  /// خرجت بضاعته من المخزون عند الحجز، ودفعاته تُحسب يوم دفعها.
  /// الحجوزات المسجّلة قبل هذا النظام: false.
  final bool stockTaken;

  double get remainingAmount => totalAmount - paidAmount;

  bool get isActive => status == 'active';

  Reservation({
    required this.id,
    required this.customerName,
    required this.phoneNumber,
    required this.items,
    required this.depositAmount,
    required this.totalAmount,
    this.status = 'active',
    required this.createdAt,
    this.notes = '',
    this.customerId = '',
    this.customerIsVip = false,
    double? paidAmount,
    this.capitalPaid = 0,
    this.payments = const [],
    this.stockTaken = false,
  }) : paidAmount = paidAmount ?? depositAmount;

  Map<String, dynamic> toMap() {
    return {
      'customerName': customerName,
      'phoneNumber': phoneNumber,
      'items': items.map((x) => x.toMap()).toList(),
      'depositAmount': depositAmount,
      'totalAmount': totalAmount,
      'status': status,
      'createdAt': createdAt.toIso8601String(),
      'notes': notes,
      'customerId': customerId,
      'customerIsVip': customerIsVip,
      'paidAmount': paidAmount,
      'capitalPaid': capitalPaid,
      'payments': payments.map((p) => p.toMap()).toList(),
      'stockTaken': stockTaken,
    };
  }

  factory Reservation.fromFirestore(DocumentSnapshot doc) =>
      Reservation.fromMap(doc.id, doc.data() as Map<String, dynamic>? ?? {});

  factory Reservation.fromMap(String id, Map<String, dynamic> map) {
    return Reservation(
      id: id,
      customerName: map['customerName'] ?? '',
      phoneNumber: map['phoneNumber'] ?? '',
      items: List<SaleItem>.from((map['items'] as List? ?? []).map((x) => SaleItem.fromMap(x))),
      depositAmount: (map['depositAmount'] ?? 0.0).toDouble(),
      totalAmount: (map['totalAmount'] ?? 0.0).toDouble(),
      status: map['status'] ?? 'active',
      createdAt: map['createdAt'] != null ? DateTime.parse(map['createdAt']) : DateTime.now(),
      notes: map['notes'] ?? '',
      customerId: map['customerId'] ?? '',
      customerIsVip: map['customerIsVip'] ?? false,
      paidAmount: (map['paidAmount'] as num?)?.toDouble(),
      capitalPaid: (map['capitalPaid'] as num? ?? 0).toDouble(),
      payments: (map['payments'] as List? ?? const [])
          .map(ReservationPayment.tryParse)
          .whereType<ReservationPayment>()
          .toList(),
      stockTaken: map['stockTaken'] == true,
    );
  }
}
