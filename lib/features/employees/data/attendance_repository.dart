import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/presentation/providers/auth_provider.dart';
import '../domain/attendance.dart';

CollectionReference<Map<String, dynamic>> _attendance(String storeId) =>
    FirebaseFirestore.instance
        .collection('stores')
        .doc(storeId)
        .collection('attendance');

/// حضور كل العمال في شهر (`yyyy-MM`).
final attendanceMonthProvider =
    StreamProvider.family<List<AttendanceDay>, String>((ref, month) {
  final storeId = ref.watch(storeIdProvider);
  if (storeId == null || storeId.isEmpty) return Stream.value(const []);
  return _attendance(storeId)
      .where('month', isEqualTo: month)
      .snapshots()
      .map((s) => s.docs.map((d) => AttendanceDay.fromMap(d.data())).toList());
});

/// يسجّل تمريرة بطاقة ويرجع ما فُهم منها.
Future<ScanOutcome> recordScan(
    String storeId, String employeeId, DateTime now) async {
  final ref = _attendance(storeId).doc('${employeeId}_${dayKey(now)}');

  Map<String, dynamic>? data;
  try {
    data = (await ref.get()).data();
  } catch (_) {
    // بلا شبكة ولا نسخة محلية: نعامله كأول تمريرة. الدمج لا يمحو ما سبق.
    data = null;
  }
  final outcome =
      applyScan(data == null ? null : AttendanceDay.fromMap(data), now);
  if (outcome.kind == ScanKind.duplicate) return outcome;

  final session = outcome.session;
  // بلا await: بلا شبكة لا يكتمل المستقبل إلا عند عودتها.
  ref.set({
    'employeeId': employeeId,
    'date': dayKey(now),
    'month': monthKey(now),
    'sessions': {
      session.key: {
        'in': session.checkIn.toIso8601String(),
        if (session.checkOut != null)
          'out': session.checkOut!.toIso8601String(),
      },
    },
  }, SetOptions(merge: true)).catchError((Object e) {
    debugPrint('attendance write failed -> $e');
  });
  return outcome;
}

/// يسجّل خروجاً يدوياً لحصّة نسي العامل تمرير بطاقته عند خروجها.
///
/// بلا await كما في [recordScan]: بلا شبكة يُحفظ محلياً ويُرفع عند عودتها.
void setCheckOut(String storeId, AttendanceDay day, AttendanceSession session,
    DateTime out) {
  if (!out.isAfter(session.checkIn)) {
    throw ArgumentError('الخروج يجب أن يكون بعد الدخول');
  }
  _attendance(storeId).doc('${day.employeeId}_${day.date}').set({
    'sessions': {
      session.key: {
        'in': session.checkIn.toIso8601String(),
        'out': out.toIso8601String(),
      },
    },
  }, SetOptions(merge: true)).catchError((Object e) {
    debugPrint('attendance checkout failed -> $e');
  });
}
