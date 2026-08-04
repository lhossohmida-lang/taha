import 'package:cloud_firestore/cloud_firestore.dart';

class EmployeeTransaction {
  final String id;
  final String employeeId;
  final String type; // 'advance' (Avance), 'salary_payment'
  final double amount;
  final DateTime date;
  final String note;

  EmployeeTransaction({
    required this.id,
    required this.employeeId,
    required this.type,
    required this.amount,
    required this.date,
    this.note = '',
  });

  Map<String, dynamic> toMap() {
    return {
      'employeeId': employeeId,
      'type': type,
      'amount': amount,
      'date': date.toIso8601String(),
      'note': note,
    };
  }

  factory EmployeeTransaction.fromFirestore(DocumentSnapshot doc) {
    final map = doc.data() as Map<String, dynamic>? ?? {};
    return EmployeeTransaction(
      id: doc.id,
      employeeId: map['employeeId'] ?? '',
      type: map['type'] ?? 'advance',
      amount: (map['amount'] ?? 0.0).toDouble(),
      date: map['date'] != null ? DateTime.parse(map['date']) : DateTime.now(),
      note: map['note'] ?? '',
    );
  }
}
