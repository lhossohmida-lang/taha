import 'package:cloud_firestore/cloud_firestore.dart';

class ExpenseAccount {
  final String id;
  final String name;
  final double totalExpenses;
  final DateTime createdAt;

  ExpenseAccount({
    required this.id,
    required this.name,
    this.totalExpenses = 0.0,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'totalExpenses': totalExpenses,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory ExpenseAccount.fromFirestore(DocumentSnapshot doc) {
    final map = doc.data() as Map<String, dynamic>? ?? {};
    return ExpenseAccount(
      id: doc.id,
      name: map['name'] ?? '',
      totalExpenses: (map['totalExpenses'] ?? 0.0).toDouble(),
      createdAt: map['createdAt'] != null ? DateTime.parse(map['createdAt']) : DateTime.now(),
    );
  }
}
