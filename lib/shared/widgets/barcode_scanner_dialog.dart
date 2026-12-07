import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../services/google_code_scanner.dart';
import '../utils/barcode_matcher.dart';

// ─── الصيغ المقبولة ───────────────────────────────────────────────────────────

/// الصيغ التي يستعملها المحل فعلاً.
const List<BarcodeFormat> kShopBarcodeFormats = [
  BarcodeFormat.code128,
  BarcodeFormat.code39,
  BarcodeFormat.code93,
  BarcodeFormat.ean13,
  BarcodeFormat.ean8,
  BarcodeFormat.upcA,
  BarcodeFormat.upcE,
  BarcodeFormat.itf14,
  BarcodeFormat.qrCode,
];

// ─── تطبيع الأرقام ────────────────────────────────────────────────────────────

/// يحوّل الأرقام العربية-الهندية (٠١٢٣...) إلى لاتينية (0123...).
String _normalizeDigits(String raw) {
  return BarcodeMatcher.normalize(raw);
}

/// يتحقق من صحة الباركود: صيغ البقالة الشائعة أو Code-128 أحرف عامة.
bool _isValidBarcode(String code) {
  final normalized = _normalizeDigits(code).trim();
  if (normalized.isEmpty) return false;
  // EAN-8, EAN-13, UPC-A (12), UPC-E (6-8)
  // Accept short numeric results too: the POS will resolve a unique barcode
  // prefix when the label was cut off at its edge.
  final isNumeric = RegExp(r'^\d{1,18}$').hasMatch(normalized);
  // Code-128 / Code-39 / QR
  final isAlphanumeric = normalized.length >= 3 && normalized.length <= 60;
  return isNumeric || isAlphanumeric;
}

// ─── BarcodeScannerDialog ─────────────────────────────────────────────────────

/// ماسح باركود بتبويبين: كاميرا + إدخال يدوي.
///
/// الاستخدام:
/// ```dart
/// final code = await showBarcodeScannerDialog(context);
/// if (code != null) { /* استعمل الكود */ }
/// ```
///
/// ## ضمانات منع التجميد
/// - `_scanned` يمنع معالجة أكثر من نتيجة واحدة.
/// - `controller.dispose()` يُستدعى في كل المسارات (نجاح/إغلاق/خطأ).
/// - لا يوجد صنف CSS يُخفي التطبيق (هذا خاص بـ Capacitor/WebView).
class BarcodeScannerDialog extends StatefulWidget {
  const BarcodeScannerDialog({super.key});

  @override
  State<BarcodeScannerDialog> createState() => _BarcodeScannerDialogState();
}

class _BarcodeScannerDialogState extends State<BarcodeScannerDialog>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  // ── حالة المسح ──────────────────────────────────────────────────────────────
  bool _scanned = false; // حارس ضد التكرار

  // ── كاميرا ──────────────────────────────────────────────────────────────────
  MobileScannerController? _cameraController;
  _CameraState _cameraState = _CameraState.loading;
  String _cameraError = '';

  // ── إدخال يدوي ──────────────────────────────────────────────────────────────
  final _manualController = TextEditingController();
  final _manualFocus = FocusNode();

  // ── خط المسح المتحرك ────────────────────────────────────────────────────────
  late final AnimationController _lineAnim;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(_onTabChanged);

    _lineAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);

    // ابدأ الكاميرا فوراً
    _startCamera();
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _lineAnim.dispose();
    _stopCamera(); // ضمان نهائي — يُنفَّذ حتى لو أُغلق قبل اكتمال الفتح
    _manualController.dispose();
    _manualFocus.dispose();
    super.dispose();
  }

  // ── تبديل التبويب ────────────────────────────────────────────────────────────

  void _onTabChanged() {
    if (_tabController.index == 1) {
      // تبويب الإدخال اليدوي: أوقف الكاميرا لتوفير البطارية
      _pauseCamera();
      Future.delayed(const Duration(milliseconds: 100), () {
        if (mounted) _manualFocus.requestFocus();
      });
    } else {
      // تبويب الكاميرا: أعِد تشغيلها
      _resumeCamera();
    }
  }

  // ── إدارة الكاميرا ──────────────────────────────────────────────────────────

  Future<void> _startCamera() async {
    if (!mounted) return;
    setState(() {
      _cameraState = _CameraState.loading;
      _cameraError = '';
    });

    try {
      _cameraController = MobileScannerController(
        cameraResolution: const Size(1920, 1080),
        formats: kShopBarcodeFormats,
        detectionSpeed: DetectionSpeed.unrestricted,
        autoZoom: true,
        facing: CameraFacing.back,
      );

      if (mounted) {
        setState(() => _cameraState = _CameraState.ready);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _cameraState = _CameraState.error;
          _cameraError = e.toString();
        });
      }
    }
  }

  void _stopCamera() {
    try {
      _cameraController?.dispose();
    } catch (_) {}
    _cameraController = null;
  }

  Future<void> _pauseCamera() async {
    try {
      await _cameraController?.stop();
    } catch (_) {}
  }

  Future<void> _resumeCamera() async {
    try {
      await _cameraController?.start();
    } catch (_) {}
  }

  Future<void> _retryCamera() async {
    _stopCamera();
    await _startCamera();
  }

  // ── معالجة النتيجة ──────────────────────────────────────────────────────────

  void _handleDetect(BarcodeCapture capture) {
    if (_scanned || !mounted) return;

    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue?.trim() ?? '';
      if (raw.isEmpty) continue;

      final code = _normalizeDigits(raw);
      if (!_isValidBarcode(code)) continue;

      _scanned = true;
      HapticFeedback.mediumImpact();

      // أوقف الكاميرا أولاً ثم أغلق النافذة — منع أي حدث إضافي
      try {
        _cameraController?.stop();
      } catch (_) {}

      if (mounted) Navigator.of(context).pop(code);
      return;
    }
  }

  void _submitManual() {
    final raw = _manualController.text.trim();
    if (raw.isEmpty) return;
    final code = _normalizeDigits(raw);
    if (!_isValidBarcode(code)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('الباركود غير صحيح — تحقق من الأرقام'),
          backgroundColor: Colors.red,
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }
    if (_scanned || !mounted) return;
    _scanned = true;
    Navigator.of(context).pop(code);
  }

  void _onManualChanged(String value) {
    final normalized = _normalizeDigits(value);
    // تحديث التحويل إذا كانت الأرقام عربية
    if (normalized != value) {
      _manualController.value = _manualController.value.copyWith(
        text: normalized,
        selection: TextSelection.collapsed(offset: normalized.length),
      );
    }
    // إرسال تلقائي عند طول صحيح (6, 8, 12, 13)
    final clean = normalized.replaceAll(RegExp(r'\s'), '');
    if (RegExp(r'^\d{8}$').hasMatch(clean) ||
        RegExp(r'^\d{12}$').hasMatch(clean) ||
        RegExp(r'^\d{13}$').hasMatch(clean)) {
      _manualController.text = clean;
      _submitManual();
    }
  }

  // ── الواجهة ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 640),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── رأس الحوار ──────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 8, 0),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFA2829F).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.qr_code_scanner,
                      color: Color(0xFFA2829F),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'مسح الباركود',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'إغلاق',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            // ── تبويبان ──────────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Container(
                height: 42,
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: TabBar(
                  controller: _tabController,
                  labelColor: Colors.white,
                  unselectedLabelColor: Colors.grey.shade600,
                  indicator: BoxDecoration(
                    color: const Color(0xFFA2829F),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  indicatorSize: TabBarIndicatorSize.tab,
                  dividerColor: Colors.transparent,
                  tabs: const [
                    Tab(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.camera_alt_outlined, size: 18),
                          SizedBox(width: 6),
                          Text(
                            'كاميرا',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                    Tab(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.keyboard_outlined, size: 18),
                          SizedBox(width: 6),
                          Text(
                            'يدوي',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ── محتوى التبويبات ───────────────────────────────────────────────
            Flexible(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: TabBarView(
                  controller: _tabController,
                  children: [_buildCameraTab(), _buildManualTab()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── تبويب الكاميرا ────────────────────────────────────────────────────────

  Widget _buildCameraTab() {
    return Column(
      children: [
        // معاينة الكاميرا
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: _buildCameraPreview(),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'وجّه الكاميرا نحو الباركود — يُقرأ تلقائياً',
          style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _buildCameraPreview() {
    switch (_cameraState) {
      case _CameraState.loading:
        return _buildStateBox(
          icon: const SizedBox(
            width: 36,
            height: 36,
            child: CircularProgressIndicator(
              color: Color(0xFFA2829F),
              strokeWidth: 3,
            ),
          ),
          message: 'جارٍ تشغيل الكاميرا...',
        );

      case _CameraState.error:
        return _buildStateBox(
          icon: const Icon(
            Icons.videocam_off_outlined,
            size: 48,
            color: Colors.grey,
          ),
          message: 'تعذّر فتح الكاميرا\n$_cameraError',
          action: TextButton.icon(
            onPressed: _retryCamera,
            icon: const Icon(Icons.refresh),
            label: const Text('إعادة المحاولة'),
          ),
        );

      case _CameraState.ready:
        if (_cameraController == null) {
          return _buildStateBox(
            icon: const Icon(
              Icons.videocam_off_outlined,
              size: 48,
              color: Colors.grey,
            ),
            message: 'الكاميرا غير متاحة',
            action: TextButton.icon(
              onPressed: _retryCamera,
              icon: const Icon(Icons.refresh),
              label: const Text('إعادة المحاولة'),
            ),
          );
        }
        return Stack(
          fit: StackFit.expand,
          children: [
            // بث الكاميرا
            MobileScanner(
              controller: _cameraController!,
              onDetect: _handleDetect,
              errorBuilder: (context, error) => _buildStateBox(
                icon: const Icon(
                  Icons.videocam_off_outlined,
                  size: 48,
                  color: Colors.grey,
                ),
                message: 'خطأ في الكاميرا: ${error.errorCode.name}',
                action: TextButton.icon(
                  onPressed: _retryCamera,
                  icon: const Icon(Icons.refresh),
                  label: const Text('إعادة المحاولة'),
                ),
              ),
            ),

            // طبقة تعتيم على الحواف
            IgnorePointer(child: CustomPaint(painter: _ScanOverlayPainter())),

            // إطار توجيه
            IgnorePointer(
              child: Center(
                child: Container(
                  width: 240,
                  height: 120,
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: const Color(0xFF30D158),
                      width: 2.5,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),

            // خط مسح متحرك
            IgnorePointer(
              child: Center(
                child: AnimatedBuilder(
                  animation: _lineAnim,
                  builder: (_, __) {
                    return Transform.translate(
                      offset: Offset(0, (_lineAnim.value * 2 - 1) * 55),
                      child: Container(
                        width: 232,
                        height: 2,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Colors.transparent,
                              const Color(0xFF30D158).withValues(alpha: 0.9),
                              Colors.transparent,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(1),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),

            // زر الفلاش
            Positioned(
              top: 8,
              right: 8,
              child: Material(
                color: Colors.black38,
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => _cameraController?.toggleTorch(),
                  child: const Padding(
                    padding: EdgeInsets.all(8),
                    child: Icon(Icons.flash_on, color: Colors.white, size: 20),
                  ),
                ),
              ),
            ),

            // زر تبديل الكاميرا
            Positioned(
              top: 8,
              left: 8,
              child: Material(
                color: Colors.black38,
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => _cameraController?.switchCamera(),
                  child: const Padding(
                    padding: EdgeInsets.all(8),
                    child: Icon(
                      Icons.cameraswitch_outlined,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
    }
  }

  Widget _buildStateBox({
    required Widget icon,
    required String message,
    Widget? action,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: Colors.grey),
            ),
            if (action != null) ...[const SizedBox(height: 12), action],
          ],
        ),
      ),
    );
  }

  // ── تبويب الإدخال اليدوي ─────────────────────────────────────────────────

  Widget _buildManualTab() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFFA2829F).withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: const Color(0xFFA2829F).withValues(alpha: 0.2),
            ),
          ),
          child: Column(
            children: [
              const Icon(
                Icons.keyboard_outlined,
                color: Color(0xFFA2829F),
                size: 40,
              ),
              const SizedBox(height: 12),
              const Text(
                'أدخل رقم الباركود يدوياً',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              const SizedBox(height: 6),
              Text(
                'يُرسَل تلقائياً عند 8 أو 12 أو 13 رقماً',
                style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _manualController,
                focusNode: _manualFocus,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 3,
                ),
                textAlign: TextAlign.center,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[\d٠-٩]')),
                ],
                decoration: InputDecoration(
                  hintText: '000000000000',
                  hintStyle: TextStyle(
                    color: Colors.grey.shade300,
                    letterSpacing: 3,
                    fontSize: 20,
                  ),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: const Color(0xFFA2829F).withOpacity(0.4),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: Color(0xFFA2829F),
                      width: 2,
                    ),
                  ),
                  suffixIcon: ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _manualController,
                    builder: (_, v, __) => v.text.isEmpty
                        ? const SizedBox.shrink()
                        : IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () {
                              _manualController.clear();
                              _manualFocus.requestFocus();
                            },
                          ),
                  ),
                ),
                onChanged: _onManualChanged,
                onSubmitted: (_) => _submitManual(),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFA2829F),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _submitManual,
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text(
                    'تأكيد',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'أو انقر على "كاميرا" لمسح الباركود بالكاميرا',
          style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
        ),
      ],
    );
  }
}

// ─── حالة الكاميرا ────────────────────────────────────────────────────────────

enum _CameraState { loading, ready, error }

// ─── رسّام طبقة التعتيم ──────────────────────────────────────────────────────

class _ScanOverlayPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.black.withValues(alpha: 0.38);
    final center = Offset(size.width / 2, size.height / 2);
    const scanW = 240.0;
    const scanH = 120.0;
    final scanRect = Rect.fromCenter(
      center: center,
      width: scanW,
      height: scanH,
    );
    final fullRect = Rect.fromLTWH(0, 0, size.width, size.height);
    // رسم التعتيم حول إطار المسح
    final path = Path()
      ..addRect(fullRect)
      ..addRRect(RRect.fromRectAndRadius(scanRect, const Radius.circular(12)))
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ─── دالة مساعدة عامة ────────────────────────────────────────────────────────

/// يمسح باركوداً واحداً ثم يُغلق الكاميرا.
///
/// يُجرَّب ماسح جوجل الرسمي أولاً على أندرويد،
/// وإن لم تكن وحدته متوفّرة نفتح الـ Dialog الجديد بتبويبين.
Future<String?> scanBarcodeOnce(BuildContext context) async {
  // على أندرويد: جرّب ماسح جوجل أولاً (بدون إذن صريح)
  if (GoogleCodeScanner.isAvailable && GoogleCodeScanner.isModuleReady) {
    try {
      return await GoogleCodeScanner.scan();
    } catch (e) {
      debugPrint('scanBarcodeOnce: google scanner failed -> $e');
      // نُكمل بالـ Dialog الجديد
    }
  }
  if (!context.mounted) return null;
  return showDialog<String>(
    context: context,
    barrierDismissible: true,
    builder: (_) => const BarcodeScannerDialog(),
  );
}
