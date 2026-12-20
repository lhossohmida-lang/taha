import 'package:cloud_firestore/cloud_firestore.dart';

class CreditAccount {
  final String id;
  final String customerName;
  final String phoneNumber;
  final double totalDebt;
  final double paidAmount;
  final DateTime createdAt;
  final String notes;

  /// تاريخ آخر دفعة (يُحفظ منذ نظام الرسائل؛ الحسابات القديمة بلا قيمة).
  final DateTime? lastPaymentAt;

  double get remainingAmount => totalDebt - paidAmount;

  CreditAccount({
    required this.id,
    required this.customerName,
    required this.phoneNumber,
    required this.totalDebt,
    required this.paidAmount,
    required this.createdAt,
    this.notes = '',
    this.lastPaymentAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'customerName': customerName,
      'phoneNumber': phoneNumber,
      'totalDebt': totalDebt,
      'paidAmount': paidAmount,
      'createdAt': createdAt.toIso8601String(),
      'notes': notes,
      if (lastPaymentAt != null) 'lastPaymentAt': lastPaymentAt!.toIso8601String(),
    };
  }

  factory CreditAccount.fromFirestore(DocumentSnapshot doc) {
    final map = doc.data() as Map<String, dynamic>? ?? {};
    return CreditAccount(
      id: doc.id,
      customerName: map['customerName'] ?? '',
      phoneNumber: map['phoneNumber'] ?? '',
      totalDebt: (map['totalDebt'] ?? 0.0).toDouble(),
      paidAmount: (map['paidAmount'] ?? 0.0).toDouble(),
      createdAt: map['createdAt'] != null ? DateTime.parse(map['createdAt']) : DateTime.now(),
      notes: map['notes'] ?? '',
      lastPaymentAt: DateTime.tryParse('${map['lastPaymentAt'] ?? ''}'),
    );
  }
}

class CreditPayment {
  final String id;
  final String accountId;
  final double amountPaid;
  final DateTime timestamp;
  final String cashierId;
  final String note;

  CreditPayment({
    required this.id,
    required this.accountId,
    required this.amountPaid,
    required this.timestamp,
    required this.cashierId,
    this.note = '',
  });

  Map<String, dynamic> toMap() {
    return {
      'accountId': accountId,
      'amountPaid': amountPaid,
      'timestamp': timestamp.toIso8601String(),
      'cashierId': cashierId,
      'note': note,
    };
  }

  factory CreditPayment.fromFirestore(DocumentSnapshot doc) {
    final map = doc.data() as Map<String, dynamic>? ?? {};
    return CreditPayment(
      id: doc.id,
      accountId: map['accountId'] ?? '',
      amountPaid: (map['amountPaid'] ?? 0.0).toDouble(),
      timestamp: map['timestamp'] != null ? DateTime.parse(map['timestamp']) : DateTime.now(),
      cashierId: map['cashierId'] ?? '',
      note: map['note'] ?? '',
    );
  }
}
