import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:taha_boutique/features/sales/domain/models/sale_model.dart';

class Reservation {
  final String id;
  final String customerName;
  final String phoneNumber;
  final List<SaleItem> items;
  final double depositAmount;
  final double totalAmount;
  final String status; // 'active', 'completed', 'cancelled'
  final DateTime createdAt;
  final String notes;

  /// معرّف الزبون في خانة الزبائن (إن كان مسجّلاً).
  final String customerId;
  final bool customerIsVip;

  double get remainingAmount => totalAmount - depositAmount;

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
  });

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
    };
  }

  factory Reservation.fromFirestore(DocumentSnapshot doc) {
    final map = doc.data() as Map<String, dynamic>? ?? {};
    return Reservation(
      id: doc.id,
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
    );
  }
}
