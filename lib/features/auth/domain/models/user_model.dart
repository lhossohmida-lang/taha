import 'package:cloud_firestore/cloud_firestore.dart';

class UserModel {
  final String uid;
  final String email;
  final String name;
  final String role; // 'admin' or 'employee'
  final List<String> allowedScreens; // e.g., ['/sales', '/inventory']
  final double salary;
  final String salaryType; // 'daily' or 'monthly'
  final double
  withdrawnAmount; // The amount withdrawn (expenses/advances) by this employee
  final DateTime createdAt;

  /// معرّف المتجر الذي ينتمي إليه هذا المستخدم.
  /// - Admin: storeId = uid الخاص به
  /// - Employee: storeId = uid الأدمن الذي أنشأ هذا الموظف
  final String storeId;

  /// برنامج دوام العامل: فترات العمل في الأسبوع.
  ///
  /// كل عنصر بصيغة `'يوم_فترة'` مثل `'sat_am'` و`'sat_pm'`، فيمكن للعامل
  /// أن يعمل نصف يوم (صباحاً فقط أو مساءً فقط). قائمة فارغة = بلا برنامج
  /// محدّد (السلوك القديم لكل الحسابات السابقة).
  final List<String> shifts;

  /// باركود بطاقة العامل (فارغ = لم تُصدر بعد).
  final String badgeCode;

  /// تاريخ إصدار البطاقة — لا يُحسب غياب قبله.
  final DateTime? badgeSince;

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
    this.shifts = const [],
    this.badgeCode = '',
    this.badgeSince,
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
      'shifts': shifts,
      'badgeCode': badgeCode,
      'badgeSince': badgeSince?.toIso8601String(),
    };
  }

  /// عدد أيام العمل في الأسبوع (اليوم الذي فيه فترة واحدة يُحسب نصف يوم).
  double get weeklyDays {
    if (shifts.isEmpty) return 0;
    return shifts.length / 2;
  }

  bool worksAt(String day, String period) => shifts.contains('${day}_$period');

  factory UserModel.fromMap(Map<String, dynamic> map, String id) {
    final rawAllowed = map['allowedScreens'];
    final allowed = rawAllowed is List
        ? rawAllowed
              .whereType<Object>()
              .map((screen) {
                final value = screen.toString().trim();
                if (value.isEmpty) return '';
                return value.startsWith('/') ? value : '/$value';
              })
              .where((screen) => screen.isNotEmpty)
              .toSet()
              .toList()
        : const <String>[];

    return UserModel(
      uid: id,
      email: map['email'] ?? '',
      name: map['name'] ?? '',
      role: map['role'] ?? 'employee',
      allowedScreens: allowed,
      salary: (map['salary'] ?? 0.0).toDouble(),
      salaryType: map['salaryType'] ?? 'monthly',
      withdrawnAmount: (map['withdrawnAmount'] ?? 0.0).toDouble(),
      createdAt: _parseDate(map['createdAt']),
      storeId: map['storeId'] ?? id, // fallback: storeId = uid (admin case)
      shifts: List<String>.from(map['shifts'] ?? const []),
      badgeCode: map['badgeCode'] ?? '',
      badgeSince: DateTime.tryParse('${map['badgeSince']}'),
    );
  }

  static DateTime _parseDate(dynamic value) {
    if (value == null) return DateTime.now();
    if (value is Timestamp) return value.toDate();
    if (value is String) return DateTime.tryParse(value) ?? DateTime.now();
    return DateTime.now();
  }
}
