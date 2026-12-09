import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/presentation/providers/auth_provider.dart';
import 'print_queue_service.dart';

/// نتيجة محاولة الطباعة: أين طُبعت، حتى تعرف الواجهة ماذا تقول للمستخدم.
enum PrintTarget {
  /// طُبعت على طابعة هذا الجهاز مباشرة.
  local,

  /// أُرسلت إلى حاسوب المحل ليطبعها.
  sentToPc,

  /// فشل الإرسال (لا اتصال أو لا محل).
  failed,
}

/// «اطبع هنا إن كنت على الحاسوب، وإلّا أرسل الأمر إلى حاسوب المحل».
///
/// الهاتف لا طابعة له: عندما تؤكّد البائعة طلباً من هاتفها يصل الأمر إلى
/// الحاسوب الموصول بالطابعة فيطبع الوصل أو التيكت أو ملصق الطلب هناك.
class RemotePrint {
  /// [localPrint] ينفَّذ على الحاسوب فقط. على الهاتف يُرسَل أمر بدلاً منه.
  static Future<PrintTarget> run(
    WidgetRef ref, {
    required String kind,
    required String refId,
    int copies = 1,
    String title = '',
    Map<String, dynamic>? payload,
    required Future<void> Function() localPrint,
  }) async {
    if (isPrintHost) {
      await localPrint();
      return PrintTarget.local;
    }
    return sendToPc(ref,
        kind: kind,
        refId: refId,
        copies: copies,
        title: title,
        payload: payload);
  }

  /// إرسال أمر الطباعة إلى حاسوب المحل بلا طباعة محلية.
  static Future<PrintTarget> sendToPc(
    WidgetRef ref, {
    required String kind,
    required String refId,
    int copies = 1,
    String title = '',
    Map<String, dynamic>? payload,
  }) async {
    final service = ref.read(printQueueServiceProvider);
    if (service == null) return PrintTarget.failed;
    try {
      await service.enqueue(
        kind: kind,
        refId: refId,
        copies: copies,
        title: title,
        payload: payload,
        createdBy: ref.read(currentUserProvider).value?.uid ?? '',
      );
      return PrintTarget.sentToPc;
    } catch (e) {
      debugPrint('RemotePrint: enqueue failed -> $e');
      return PrintTarget.failed;
    }
  }
}
