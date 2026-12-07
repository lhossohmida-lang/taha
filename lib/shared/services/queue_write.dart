import 'dart:async';

import 'package:flutter/foundation.dart';

/// كتابة Firestore تُحفظ في الجهاز فوراً، لكن مستقبلها لا يكتمل إلا بعد تأكيد
/// الخادم — فانتظاره بلا إنترنت يجمّد الواجهة. نتركها تُرسل حين يعود الاتصال.
void queueWrite(Future<void> write) {
  unawaited(write.catchError((Object e) => debugPrint('write failed: $e')));
}
