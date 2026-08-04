import 'package:cloud_firestore/cloud_firestore.dart';

class CashTransaction {
  final String id;
  final String type; // Income, Expense, Withdrawal, Initial
  final double amount;
  final String note;
  final DateTime timestamp;
  final String userId;
  final String? recipientId;
  final String? recipientName;
  final String? recipientType; // 'employee', 'expense_account'

  /// رقم الفاتورة المرتبطة بهذه الحركة (إن كانت ناتجة عن بيعة).
  /// يسمح بحذف الفاتورة وحركتها النقدية معاً وإرجاع المنتجات للمخزون.
  final String? saleId;

  CashTransaction({
    required this.id,
    required this.type,
    required this.amount,
    required this.note,
    required this.timestamp,
    required this.userId,
    this.recipientId,
    this.recipientName,
    this.recipientType,
    this.saleId,
  });

  bool get isFromSale => saleId != null && saleId!.isNotEmpty;

  Map<String, dynamic> toMap() {
    return {
      'type': type,
      'amount': amount,
      'note': note,
      'timestamp': timestamp.toIso8601String(),
      'userId': userId,
      'recipientId': recipientId,
      'recipientName': recipientName,
      'recipientType': recipientType,
      'saleId': saleId,
    };
  }

  factory CashTransaction.fromFirestore(DocumentSnapshot doc) {
    final map = doc.data() as Map<String, dynamic>? ?? {};
    return CashTransaction(
      id: doc.id,
      type: map['type'] ?? 'Income',
      amount: (map['amount'] ?? 0.0).toDouble(),
      note: map['note'] ?? '',
      timestamp: map['timestamp'] != null ? DateTime.parse(map['timestamp']) : DateTime.now(),
      userId: map['userId'] ?? '',
      recipientId: map['recipientId'],
      recipientName: map['recipientName'],
      recipientType: map['recipientType'],
      saleId: map['saleId'],
    );
  }
}
