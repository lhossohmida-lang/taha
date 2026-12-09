import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/settings/data/print_design_repository.dart';
import '../../features/settings/data/settings_repository.dart';
import 'print_queue_service.dart';
import 'remote_print.dart';
import 'slip.dart';

/// يطبع وصل الاستبدال أو الإرجاع، ويقول للبائعة أين طُبع.
///
/// على الحاسوب يطبع هنا، وعلى الهاتف يُرسَل إلى حاسوب المحل. فشل الطباعة لا
/// يُلغي العملية: المال والمخزون سُجّلا قبلها.
Future<void> printSlip(
  WidgetRef ref,
  ScaffoldMessengerState messenger,
  Slip slip,
) async {
  try {
    final where = await RemotePrint.run(
      ref,
      kind: PrintJobKind.slip,
      refId: slip.saleId,
      title: slip.title,
      payload: slip.toMap(),
      localPrint: () => slip.print(
        settings: ref.read(printSettingsProvider),
        design: ref.read(printDesignProvider),
      ),
    );
    if (where != PrintTarget.local) {
      messenger.showSnackBar(SnackBar(
        content: Text(where == PrintTarget.sentToPc
            ? 'أُرسل ${slip.title} إلى طابعة الحاسوب 🖨'
            : 'تعذّر إرسال ${slip.title} إلى الحاسوب'),
        backgroundColor:
            where == PrintTarget.sentToPc ? Colors.blueGrey : Colors.orange,
      ));
    }
  } catch (e) {
    messenger.showSnackBar(SnackBar(
      content: Text('تعذّرت الطباعة: $e'),
      backgroundColor: Colors.orange,
    ));
  }
}
