import 'package:cloud_firestore/cloud_firestore.dart';

class UserModel {
  final String uid;
  final String email;
  final String name;
  final String role; // 'admin' or 'employee'
  final List<String> allowedScreens; // e.g., ['/sales', '/inventory']
  final double salary;
  final String salaryType; // 'daily' or 'monthly'
  final double withdrawnAmount; // The amount withdrawn (expenses/advances) by this employee
  final DateTime createdAt;
  /// معرّف المتجر الذي ينتمي إليه هذا المستخدم.
  /// - Admin: storeId = uid الخاص به
  /// - Employee: storeId = uid الأدمن الذي أنشأ هذا الموظف
  final String storeId;

  UserModel({
    required this.uid,
    required this.email,
    required this.name,
    required this.role,
    this.allowedScreens = const [],
    this.salary = 0.0,
    this.salaryType = 'monthly',
    this.withdrawnAmount = 0.0,
    required this.createdAt,
    String? storeId,
  }) : storeId = storeId ?? uid; // Admin default: storeId = uid

  bool get isAdmin => role == 'admin';
  double get remainingSalary => salary - withdrawnAmount;

  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'email': email,
      'name': name,
      'role': role,
      'allowedScreens': allowedScreens,
      'salary': salary,
      'salaryType': salaryType,
      'withdrawnAmount': withdrawnAmount,
      'createdAt': createdAt.toIso8601String(),
      'storeId': storeId,
    };
  }

  factory UserModel.fromMap(Map<String, dynamic> map, String id) {
    return UserModel(
      uid: id,
      email: map['email'] ?? '',
      name: map['name'] ?? '',
      role: map['role'] ?? 'employee',
      allowedScreens: List<String>.from(map['allowedScreens'] ?? []),
      salary: (map['salary'] ?? 0.0).toDouble(),
      salaryType: map['salaryType'] ?? 'monthly',
      withdrawnAmount: (map['withdrawnAmount'] ?? 0.0).toDouble(),
      createdAt: map['createdAt'] != null ? DateTime.parse(map['createdAt']) : DateTime.now(),
      storeId: map['storeId'] ?? id, // fallback: storeId = uid (admin case)
    );
  }
}
