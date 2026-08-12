import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';

/// نتيجة فحص طابعة واحدة.
class PrinterProbe {
  final String printerName;

  /// مقاس الصفحة الذي يستعمله الدرايفر بإعداداته الحالية (بالمليمتر).
  final double defaultWidthMm;
  final double defaultHeightMm;

  /// المقاس الذي حصلنا عليه فعلاً بعد أن فرضنا مقاس الملصق (بالمليمتر).
  final double appliedWidthMm;
  final double appliedHeightMm;

  /// المقاس الذي طلبناه (بالمليمتر).
  final double requestedWidthMm;
  final double requestedHeightMm;

  final int dpiX;
  final int dpiY;
  final String? error;

  const PrinterProbe({
    required this.printerName,
    required this.defaultWidthMm,
    required this.defaultHeightMm,
    required this.appliedWidthMm,
    required this.appliedHeightMm,
    required this.requestedWidthMm,
    required this.requestedHeightMm,
    required this.dpiX,
    required this.dpiY,
    this.error,
  });

  const PrinterProbe.failed(this.printerName, this.error)
      : defaultWidthMm = 0,
        defaultHeightMm = 0,
        appliedWidthMm = 0,
        appliedHeightMm = 0,
        requestedWidthMm = 0,
        requestedHeightMm = 0,
        dpiX = 0,
        dpiY = 0;

  /// هل قبل الدرايفر المقاس المطلوب؟ (تسامح نصف مليمتر)
  bool get accepted =>
      error == null &&
      (appliedWidthMm - requestedWidthMm).abs() < 0.5 &&
      (appliedHeightMm - requestedHeightMm).abs() < 0.5;

  /// كم ملصقاً يتقدّم الورق في كل طباعة إن رفض الدرايفر المقاس.
  double get wastedLabels =>
      requestedHeightMm <= 0 ? 0 : appliedHeightMm / requestedHeightMm;
}

// ── واجهات ويندوز ───────────────────────────────────────────────────────

typedef _CreateDCNative = IntPtr Function(
    Pointer<Utf16>, Pointer<Utf16>, Pointer<Utf16>, Pointer<Uint8>);
typedef _CreateDCDart = int Function(
    Pointer<Utf16>, Pointer<Utf16>, Pointer<Utf16>, Pointer<Uint8>);

typedef _GetDeviceCapsNative = Int32 Function(IntPtr, Int32);
typedef _GetDeviceCapsDart = int Function(int, int);

typedef _DeleteDCNative = Int32 Function(IntPtr);
typedef _DeleteDCDart = int Function(int);

typedef _OpenPrinterNative = Int32 Function(
    Pointer<Utf16>, Pointer<IntPtr>, Pointer<Uint8>);
typedef _OpenPrinterDart = int Function(
    Pointer<Utf16>, Pointer<IntPtr>, Pointer<Uint8>);

typedef _ClosePrinterNative = Int32 Function(IntPtr);
typedef _ClosePrinterDart = int Function(int);

typedef _DocumentPropertiesNative = Int32 Function(
    IntPtr, IntPtr, Pointer<Utf16>, Pointer<Uint8>, Pointer<Uint8>, Uint32);
typedef _DocumentPropertiesDart = int Function(
    int, int, Pointer<Utf16>, Pointer<Uint8>, Pointer<Uint8>, int);

typedef _OpenPrinter2Native = Int32 Function(
    Pointer<Utf16>, Pointer<IntPtr>, Pointer<Uint8>);
typedef _OpenPrinter2Dart = int Function(
    Pointer<Utf16>, Pointer<IntPtr>, Pointer<Uint8>);

typedef _SetPrinterNative = Int32 Function(
    IntPtr, Uint32, Pointer<Uint8>, Uint32);
typedef _SetPrinterDart = int Function(int, int, Pointer<Uint8>, int);

/// فحص ما يفعله درايفر الطابعة فعلاً بالمقاس الذي يطلبه التطبيق.
///
/// سبب وجود هذا الملف: حين تخرج ملصقات فارغة قبل الملصق المطبوع أو بعده،
/// يكون السبب أن صفحة الدرايفر أطول من الملصق بكثير، فتتقدّم البكرة بمقدار
/// الصفحة لا بمقدار الملصق. هذا الفحص يقيس الطول الحقيقي بالأرقام بدل
/// التخمين، فيظهر للمستخدم كم ملصقاً يُهدر في كل طباعة.
class PrinterDiagnostics {
  static const int _physicalWidth = 110;
  static const int _physicalHeight = 111;
  static const int _logPixelsX = 88;
  static const int _logPixelsY = 90;

  static const int _dmOrientation = 0x1;
  static const int _dmPaperSize = 0x2;
  static const int _dmPaperLength = 0x4;
  static const int _dmPaperWidth = 0x8;

  static const int _dmOutBuffer = 2;
  static const int _dmInBuffer = 8;

  /// DMPAPER_USER — المقاس المخصّص. تمرير 0 غير صالح وبعض الدرايفرات ترفضه.
  static const int _dmPaperUser = 256;

  // إزاحات الحقول داخل DEVMODEW (بالبايت) على ويندوز.
  static const int _offSize = 68; // dmSize
  static const int _offFields = 72; // dmFields
  static const int _offOrientation = 76;
  static const int _offPaperSize = 78;
  static const int _offPaperLength = 80;
  static const int _offPaperWidth = 82;

  static bool get isSupported => !kIsWeb && Platform.isWindows;

  /// يقيس المقاس الافتراضي للدرايفر والمقاس الذي يقبله فعلاً عند فرض
  /// [widthMm] × [heightMm].
  static PrinterProbe probe(
    String printerName, {
    required double widthMm,
    required double heightMm,
  }) {
    if (!isSupported) {
      return PrinterProbe.failed(printerName, 'الفحص متاح على ويندوز فقط');
    }

    final gdi = DynamicLibrary.open('gdi32.dll');
    final spool = DynamicLibrary.open('winspool.drv');

    final createDC =
        gdi.lookupFunction<_CreateDCNative, _CreateDCDart>('CreateDCW');
    final getDeviceCaps = gdi
        .lookupFunction<_GetDeviceCapsNative, _GetDeviceCapsDart>('GetDeviceCaps');
    final deleteDC =
        gdi.lookupFunction<_DeleteDCNative, _DeleteDCDart>('DeleteDC');
    final openPrinter = spool
        .lookupFunction<_OpenPrinterNative, _OpenPrinterDart>('OpenPrinterW');
    final closePrinter = spool
        .lookupFunction<_ClosePrinterNative, _ClosePrinterDart>('ClosePrinter');
    final documentProperties =
        spool.lookupFunction<_DocumentPropertiesNative, _DocumentPropertiesDart>(
            'DocumentPropertiesW');

    final driver = 'WINSPOOL'.toNativeUtf16();
    final device = printerName.toNativeUtf16();
    final handlePtr = calloc<IntPtr>();
    Pointer<Uint8> devmode = nullptr;

    try {
      // 1) المقاس الافتراضي للدرايفر (بلا أي تدخّل منّا).
      double defW = 0, defH = 0;
      int dpiX = 0, dpiY = 0;
      final hdcDefault = createDC(driver, device, nullptr, nullptr);
      if (hdcDefault != 0) {
        dpiX = getDeviceCaps(hdcDefault, _logPixelsX);
        dpiY = getDeviceCaps(hdcDefault, _logPixelsY);
        if (dpiX > 0 && dpiY > 0) {
          defW = getDeviceCaps(hdcDefault, _physicalWidth) / dpiX * 25.4;
          defH = getDeviceCaps(hdcDefault, _physicalHeight) / dpiY * 25.4;
        }
        deleteDC(hdcDefault);
      }

      // 2) نطلب مقاس الملصق عبر DEVMODE حقيقي من الدرايفر.
      if (openPrinter(device, handlePtr, nullptr) == 0) {
        return PrinterProbe.failed(printerName, 'تعذّر فتح الطابعة');
      }
      final handle = handlePtr.value;

      final needed =
          documentProperties(0, handle, device, nullptr, nullptr, 0);
      if (needed <= 0) {
        closePrinter(handle);
        return PrinterProbe.failed(printerName, 'تعذّر قراءة إعدادات الدرايفر');
      }

      devmode = calloc<Uint8>(needed);
      documentProperties(0, handle, device, devmode, nullptr, _dmOutBuffer);

      // أعشار المليمتر هي وحدة dmPaperWidth/dmPaperLength.
      final wTenths = (widthMm * 10).round();
      final hTenths = (heightMm * 10).round();

      final fields = devmode.cast<Uint32>() + (_offFields ~/ 4);
      fields.value = fields.value |
          _dmOrientation |
          _dmPaperSize |
          _dmPaperLength |
          _dmPaperWidth;

      devmode.cast<Int16>()[_offOrientation ~/ 2] = 1; // portrait
      devmode.cast<Int16>()[_offPaperSize ~/ 2] = _dmPaperUser;
      devmode.cast<Int16>()[_offPaperLength ~/ 2] = hTenths;
      devmode.cast<Int16>()[_offPaperWidth ~/ 2] = wTenths;

      // نمرّره عبر الدرايفر ليصحّحه ويثبّته.
      documentProperties(
          0, handle, device, devmode, devmode, _dmInBuffer | _dmOutBuffer);

      double appW = 0, appH = 0;
      final hdc = createDC(driver, device, nullptr, devmode);
      if (hdc != 0) {
        final dx = getDeviceCaps(hdc, _logPixelsX);
        final dy = getDeviceCaps(hdc, _logPixelsY);
        if (dx > 0 && dy > 0) {
          appW = getDeviceCaps(hdc, _physicalWidth) / dx * 25.4;
          appH = getDeviceCaps(hdc, _physicalHeight) / dy * 25.4;
          if (dpiX == 0) {
            dpiX = dx;
            dpiY = dy;
          }
        }
        deleteDC(hdc);
      }

      closePrinter(handle);

      return PrinterProbe(
        printerName: printerName,
        defaultWidthMm: defW,
        defaultHeightMm: defH,
        appliedWidthMm: appW,
        appliedHeightMm: appH,
        requestedWidthMm: widthMm,
        requestedHeightMm: heightMm,
        dpiX: dpiX,
        dpiY: dpiY,
      );
    } catch (e) {
      return PrinterProbe.failed(printerName, e.toString());
    } finally {
      if (devmode != nullptr) calloc.free(devmode);
      calloc.free(handlePtr);
      calloc.free(driver);
      calloc.free(device);
    }
  }

  /// حجم DEVMODE المعلن — للتشخيص فقط.
  static int devmodeSize(Pointer<Uint8> dm) => dm.cast<Int16>()[_offSize ~/ 2];

  /// يكتب مقاس الملصق في إعدادات الطابعة نفسها (الافتراضي لهذا المستخدم).
  ///
  /// فرض المقاس مع كل أمر طباعة لا يكفي دائماً: بعض درايفرات طابعات
  /// الملصقات (مثل Xprinter) تتقدّم بمقدار الفورم المضبوط فيها لا بمقدار
  /// الصفحة المرسلة، فتخرج ملصقات فارغة قبل الملصق المطبوع أو بعده.
  /// هنا نضبط الفورم في الدرايفر نفسه فيصير كل شيء متطابقاً.
  ///
  /// يستعمل `SetPrinter` مستوى 9 = الافتراضي لكل مستخدم، فلا يحتاج صلاحيات
  /// مدير. يرجع رسالة خطأ أو `null` عند النجاح.
  static String? applyPaperSize(
    String printerName, {
    required double widthMm,
    required double heightMm,
  }) {
    if (!isSupported) return 'متاح على ويندوز فقط';

    final spool = DynamicLibrary.open('winspool.drv');
    final openPrinter = spool
        .lookupFunction<_OpenPrinter2Native, _OpenPrinter2Dart>('OpenPrinterW');
    final closePrinter = spool
        .lookupFunction<_ClosePrinterNative, _ClosePrinterDart>('ClosePrinter');
    final documentProperties =
        spool.lookupFunction<_DocumentPropertiesNative, _DocumentPropertiesDart>(
            'DocumentPropertiesW');
    final setPrinter =
        spool.lookupFunction<_SetPrinterNative, _SetPrinterDart>('SetPrinterW');

    final device = printerName.toNativeUtf16();
    final handlePtr = calloc<IntPtr>();
    // PRINTER_DEFAULTSW { pDatatype, pDevMode, DesiredAccess } — 24 بايت.
    final defaults = calloc<Uint8>(24);
    Pointer<Uint8> devmode = nullptr;
    Pointer<Uint8> info9 = nullptr;

    try {
      // PRINTER_ACCESS_USE يكفي لمستوى 9.
      defaults.cast<Uint32>()[4] = _printerAccessUse;

      if (openPrinter(device, handlePtr, defaults) == 0) {
        return 'تعذّر فتح الطابعة «$printerName»';
      }
      final handle = handlePtr.value;

      final needed = documentProperties(0, handle, device, nullptr, nullptr, 0);
      if (needed <= 0) {
        closePrinter(handle);
        return 'تعذّر قراءة إعدادات الدرايفر';
      }

      devmode = calloc<Uint8>(needed);
      documentProperties(0, handle, device, devmode, nullptr, _dmOutBuffer);

      final fields = devmode.cast<Uint32>() + (_offFields ~/ 4);
      fields.value = fields.value |
          _dmOrientation |
          _dmPaperSize |
          _dmPaperLength |
          _dmPaperWidth;
      devmode.cast<Int16>()[_offOrientation ~/ 2] = 1;
      devmode.cast<Int16>()[_offPaperSize ~/ 2] = _dmPaperUser;
      devmode.cast<Int16>()[_offPaperLength ~/ 2] = (heightMm * 10).round();
      devmode.cast<Int16>()[_offPaperWidth ~/ 2] = (widthMm * 10).round();

      // الدرايفر يصحّح ما لا يقبله قبل الحفظ.
      documentProperties(
          0, handle, device, devmode, devmode, _dmInBuffer | _dmOutBuffer);

      // PRINTER_INFO_9 { LPDEVMODE pDevMode; } — مؤشّر واحد.
      info9 = calloc<Uint8>(8);
      info9.cast<Pointer<Uint8>>().value = devmode;

      final ok = setPrinter(handle, 9, info9, 0);
      closePrinter(handle);

      if (ok == 0) return 'رفض النظام حفظ المقاس في الدرايفر';
      return null;
    } catch (e) {
      return e.toString();
    } finally {
      if (devmode != nullptr) calloc.free(devmode);
      if (info9 != nullptr) calloc.free(info9);
      calloc.free(defaults);
      calloc.free(handlePtr);
      calloc.free(device);
    }
  }

  static const int _printerAccessUse = 0x00000008;
}
