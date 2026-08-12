package com.taha.boutique.taha_boutique

import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.codescanner.GmsBarcodeScannerOptions
import com.google.mlkit.vision.codescanner.GmsBarcodeScanning
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// يفتح ماسح الباركود الرسمي من جوجل (Google Code Scanner).
///
/// سبب استعماله بدل كاميرا داخل التطبيق: هو ماسح جوجل نفسه — واجهة موحّدة
/// بالزوايا الملوّنة، تركيز وإضاءة تلقائيان، ولا يحتاج صلاحية الكاميرا لأن
/// خدمات جوجل هي التي تفتح الكاميرا نيابةً عن التطبيق.
class MainActivity : FlutterActivity() {

    private val channel = "taha.boutique/code_scanner"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "scan" -> startScan(result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun startScan(result: MethodChannel.Result) {
        val options = GmsBarcodeScannerOptions.Builder()
            .setBarcodeFormats(
                Barcode.FORMAT_CODE_128,
                Barcode.FORMAT_CODE_39,
                Barcode.FORMAT_CODE_93,
                Barcode.FORMAT_EAN_13,
                Barcode.FORMAT_EAN_8,
                Barcode.FORMAT_UPC_A,
                Barcode.FORMAT_UPC_E,
                Barcode.FORMAT_ITF,
                Barcode.FORMAT_QR_CODE,
            )
            .enableAutoZoom()
            .build()

        var replied = false
        fun reply(block: () -> Unit) {
            if (!replied) {
                replied = true
                block()
            }
        }

        GmsBarcodeScanning.getClient(this, options)
            .startScan()
            .addOnSuccessListener { barcode ->
                reply { result.success(barcode.rawValue) }
            }
            .addOnCanceledListener {
                // أغلق المستخدم الماسح — ليس خطأً.
                reply { result.success(null) }
            }
            .addOnFailureListener { e ->
                reply { result.error("scan_failed", e.message, null) }
            }
    }
}
