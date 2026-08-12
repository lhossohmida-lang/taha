import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../services/google_code_scanner.dart';

class BarcodeScannerDialog extends StatefulWidget {
  /// إذا تم تمريرها، تبقى الكاميرا مفتوحة ويُستدعى هذا التابع عند كل مسح
  /// (وضع المسح المتواصل: مناسب لاستعمال الهاتف كقارئ باركود).
  /// إذا كانت `null`، تُغلق النافذة وتُرجع أول باركود (السلوك القديم).
  final void Function(String barcode)? onDetected;

  const BarcodeScannerDialog({super.key, this.onDetected});

  @override
  State<BarcodeScannerDialog> createState() => _BarcodeScannerDialogState();
}

class _BarcodeScannerDialogState extends State<BarcodeScannerDialog> {
  final MobileScannerController controller = MobileScannerController();

  bool _isScanned = false;
  String? _lastCode;
  DateTime _lastScanAt = DateTime.fromMillisecondsSinceEpoch(0);
  final List<String> _scannedCodes = [];

  bool get _isContinuous => widget.onDetected != null;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void _handleCapture(BarcodeCapture capture) {
    final barcodes = capture.barcodes;
    if (barcodes.isEmpty) return;
    final value = barcodes.first.rawValue;
    if (value == null || value.isEmpty) return;

    if (!_isContinuous) {
      if (_isScanned) return;
      setState(() => _isScanned = true);
      Navigator.of(context).pop(value);
      return;
    }

    // منع تكرار نفس الباركود إذا بقيت الكاميرا مصوّبة عليه.
    final now = DateTime.now();
    if (value == _lastCode && now.difference(_lastScanAt) < const Duration(milliseconds: 1500)) {
      return;
    }
    _lastCode = value;
    _lastScanAt = now;

    HapticFeedback.mediumImpact();
    widget.onDetected!(value);
    setState(() => _scannedCodes.insert(0, value));
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        width: 400,
        height: 540,
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(
              _isContinuous ? 'مسح متواصل بالكاميرا' : 'مسح الباركود بالكاميرا',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            if (_isContinuous)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  'كل منتج تمسحه يدخل السلة فوراً في الهاتف والحاسوب معاً',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                  textAlign: TextAlign.center,
                ),
              ),
            const SizedBox(height: 12),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: MobileScanner(
                  controller: controller,
                  onDetect: _handleCapture,
                ),
              ),
            ),
            if (_isContinuous) ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 32,
                child: _scannedCodes.isEmpty
                    ? const Center(
                        child: Text('في انتظار أول مسح...',
                            style: TextStyle(color: Colors.grey, fontSize: 12)),
                      )
                    : Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.green.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text('${_scannedCodes.length} مسح',
                                style: const TextStyle(
                                    color: Colors.green,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12)),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'آخر باركود: ${_scannedCodes.first}',
                              style: const TextStyle(fontSize: 12),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
              ),
            ],
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                _isContinuous ? 'إنهاء المسح' : 'إلغاء',
                style: TextStyle(
                  fontSize: 16,
                  color: _isContinuous ? Theme.of(context).colorScheme.primary : Colors.red,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// يمسح باركوداً واحداً.
///
/// يستعمل ماسح جوجل الرسمي على أندرويد (الواجهة ذات الزوايا الملوّنة)،
/// ويرجع إلى كاميرا التطبيق على ويندوز أو إن تعذّر تشغيل ماسح جوجل.
Future<String?> scanBarcodeOnce(BuildContext context) async {
  if (GoogleCodeScanner.isAvailable) {
    try {
      return await GoogleCodeScanner.scan();
    } catch (e) {
      debugPrint('scanBarcodeOnce: google scanner failed -> $e');
      if (!context.mounted) return null;
      // لا نُسقط الميزة: نُكمل بالماسح البديل.
    }
  }
  if (!context.mounted) return null;
  return showDialog<String>(
    context: context,
    builder: (_) => const BarcodeScannerDialog(),
  );
}

/// مسح متواصل: كل باركود يُمرَّر إلى [onCode] ثم يُعاد فتح الماسح.
///
/// ماسح جوجل يمسح مرّة واحدة ويُغلق، فنُعيد فتحه بعد كل قراءة حتى يلغي
/// المستخدم. هكذا يبقى ماسح جوجل نفسه مستعملاً في نقطة البيع أيضاً.
Future<void> scanBarcodeContinuous(
  BuildContext context,
  Future<void> Function(String code) onCode,
) async {
  if (GoogleCodeScanner.isAvailable) {
    while (true) {
      String? code;
      try {
        code = await GoogleCodeScanner.scan();
      } catch (e) {
        debugPrint('scanBarcodeContinuous: google scanner failed -> $e');
        break; // نرجع إلى الماسح البديل بالأسفل
      }
      if (code == null) return; // ألغى المستخدم = انتهى المسح
      await onCode(code);
      if (!context.mounted) return;
    }
  }

  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (_) => BarcodeScannerDialog(onDetected: (c) => onCode(c)),
  );
}
