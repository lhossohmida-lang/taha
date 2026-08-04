import 'package:cloud_firestore/cloud_firestore.dart';

/// زبون المحل. ينقسم الزبائن إلى نوعين: عاديين و VIP.
class Customer {
  final String id;
  final String name;
  final String phoneNumber;
  final bool isVip;
  final DateTime createdAt;
  final String notes;

  /// إجمالي ما اشتراه هذا الزبون (يُحدَّث تلقائياً عند كل بيعة).
  final double totalSpent;

  /// عدد الفواتير المسجّلة باسم هذا الزبون.
  final int purchaseCount;

  final DateTime? lastPurchaseAt;

  const Customer({
    required this.id,
    required this.name,
    this.phoneNumber = '',
    this.isVip = false,
    required this.createdAt,
    this.notes = '',
    this.totalSpent = 0.0,
    this.purchaseCount = 0,
    this.lastPurchaseAt,
  });

  /// اسم مُطبّع يُستعمل للبحث ومنع تكرار نفس الزبون.
  static String normalizeName(String name) => name.trim().toLowerCase();

  String get searchName => normalizeName(name);

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'searchName': searchName,
      'phoneNumber': phoneNumber,
      'isVip': isVip,
      'createdAt': createdAt.toIso8601String(),
      'notes': notes,
      'totalSpent': totalSpent,
      'purchaseCount': purchaseCount,
      'lastPurchaseAt': lastPurchaseAt?.toIso8601String(),
    };
  }

  factory Customer.fromFirestore(DocumentSnapshot doc) {
    final map = doc.data() as Map<String, dynamic>? ?? {};
    return Customer(
      id: doc.id,
      name: map['name'] ?? '',
      phoneNumber: map['phoneNumber'] ?? '',
      isVip: map['isVip'] ?? false,
      createdAt: map['createdAt'] != null
          ? DateTime.parse(map['createdAt'])
          : DateTime.now(),
      notes: map['notes'] ?? '',
      totalSpent: (map['totalSpent'] ?? 0.0).toDouble(),
      purchaseCount: (map['purchaseCount'] ?? 0).toInt(),
      lastPurchaseAt: map['lastPurchaseAt'] != null
          ? DateTime.tryParse(map['lastPurchaseAt'])
          : null,
    );
  }

  Customer copyWith({
    String? id,
    String? name,
    String? phoneNumber,
    bool? isVip,
    DateTime? createdAt,
    String? notes,
    double? totalSpent,
    int? purchaseCount,
    DateTime? lastPurchaseAt,
  }) {
    return Customer(
      id: id ?? this.id,
      name: name ?? this.name,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      isVip: isVip ?? this.isVip,
      createdAt: createdAt ?? this.createdAt,
      notes: notes ?? this.notes,
      totalSpent: totalSpent ?? this.totalSpent,
      purchaseCount: purchaseCount ?? this.purchaseCount,
      lastPurchaseAt: lastPurchaseAt ?? this.lastPurchaseAt,
    );
  }
}
