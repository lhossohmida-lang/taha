import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../services/google_code_scanner.dart';

/// الصيغ التي يستعملها المحل فعلاً.
///
/// تحديدها ضروري للسرعة: القائمة الفارغة تجعل المكتبة تجرّب **كل**
/// الترميزات على كل إطار، فتبطؤ القراءة بشدّة. الملصقات مطبوعة Code128،
/// والبقية للبضاعة التي تأتي بباركود مصنعي.
const List<BarcodeFormat> kShopBarcodeFormats = [
  BarcodeFormat.code128,
  BarcodeFormat.code39,
  BarcodeFormat.code93,
  BarcodeFormat.ean13,
  BarcodeFormat.ean8,
  BarcodeFormat.upcA,
  BarcodeFormat.upcE,
  BarcodeFormat.itf,
  BarcodeFormat.qrCode,
];

/// كاميرا مسح الباركود داخل التطبيق.
///
/// تُغلق فور قراءة أول رمز وتُرجعه. لا تُعاد فتحها تلقائياً — البائعة
/// تريد المنتج في السلة لا كاميرا تُفتح من جديد في وجهها.
class BarcodeScannerDialog extends StatefulWidget {
  const BarcodeScannerDialog({super.key});

  @override
  State<BarcodeScannerDialog> createState() => _BarcodeScannerDialogState();
}

class _BarcodeScannerDialogState extends State<BarcodeScannerDialog> {
  /// الإعدادات هنا هي الفرق بين ماسح يعمل وماسح لا يقرأ شيئاً:
  ///
  /// * `cameraResolution` — بدونها يستعمل أندرويد **640×480**، وعندها
  ///   يكون عرض أرفع خط في الباركود أقل من بكسلين حين يملأ الملصق ثلث
  ///   الإطار (وهو الوضع الطبيعي لليد)، فيستحيل فكّ الرمز. عند 1920×1080
  ///   يصير أكثر من أربعة بكسلات فيُقرأ من أول لمحة.
  /// * `formats` — تحصر الترميزات فلا تُهدر المعالجة على رموز لا نستعملها.
  /// * `unrestricted` — تفحص كل إطار بلا مهلة انتظار (الافتراضي 250 مللي).
  /// * `autoZoom` — يُقرّب الرمز الصغير تلقائياً.
  late final MobileScannerController controller = MobileScannerController(
    cameraResolution: const Size(1920, 1080),
    formats: kShopBarcodeFormats,
    detectionSpeed: DetectionSpeed.unrestricted,
    autoZoom: true,
    facing: CameraFacing.back,
  );

  bool _handled = false;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void _handleCapture(BarcodeCapture capture) {
    if (_handled) return;

    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue?.trim();
      if (value == null || value.isEmpty) continue;

      _handled = true;
      HapticFeedback.mediumImpact();
      Navigator.of(context).pop(value);
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 620),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('مسح الباركود',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold)),
                  ),
                  IconButton(
                    icon: const Icon(Icons.flash_on),
                    tooltip: 'الإضاءة',
                    onPressed: () => controller.toggleTorch(),
                  ),
                  IconButton(
                    icon: const Icon(Icons.cameraswitch_outlined),
                    tooltip: 'تبديل الكاميرا',
                    onPressed: () => controller.switchCamera(),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'وجّه الكاميرا نحو الباركود — يُقرأ تلقائياً وتُغلق الكاميرا.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      MobileScanner(
                        controller: controller,
                        onDetect: _handleCapture,
                        errorBuilder: (context, error) => Center(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.videocam_off_outlined,
                                    size: 48, color: Colors.grey),
                                const SizedBox(height: 10),
                                Text(
                                  'تعذّر فتح الكاميرا: ${error.errorCode.name}',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                      fontSize: 12, color: Colors.grey),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      // إطار توجيه: يساعد على تقريب الملصق فيملأ الإطار.
                      IgnorePointer(
                        child: Center(
                          child: Container(
                            width: 260,
                            height: 130,
                            decoration: BoxDecoration(
                              border: Border.all(
                                  color: const Color(0xFF30D158), width: 2.5),
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('إلغاء',
                  style: TextStyle(fontSize: 16, color: Colors.red)),
            ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }
}

/// يمسح باركوداً واحداً ثم تُغلق الكاميرا.
///
/// يُجرَّب ماسح جوجل الرسمي أولاً على أندرويد (واجهة الزوايا الملوّنة)،
/// وإن لم تكن وحدته متوفّرة على الجهاز نستعمل كاميرا التطبيق فوراً —
/// وهي أيضاً ML Kit لكن نماذجه مضمّنة داخل التطبيق فلا تحتاج تنزيلاً.
Future<String?> scanBarcodeOnce(BuildContext context) async {
  if (GoogleCodeScanner.isAvailable && GoogleCodeScanner.isModuleReady) {
    try {
      return await GoogleCodeScanner.scan();
    } catch (e) {
      debugPrint('scanBarcodeOnce: google scanner failed -> $e');
      // لا نُسقط الميزة: نُكمل بكاميرا التطبيق.
    }
  }
  if (!context.mounted) return null;
  return showDialog<String>(
    context: context,
    builder: (_) => const BarcodeScannerDialog(),
  );
}
