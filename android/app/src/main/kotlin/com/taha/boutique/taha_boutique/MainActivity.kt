package com.taha.boutique.taha_boutique

import com.google.android.gms.common.moduleinstall.ModuleInstall
import com.google.android.gms.common.moduleinstall.ModuleInstallRequest
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.codescanner.GmsBarcodeScanner
import com.google.mlkit.vision.codescanner.GmsBarcodeScannerOptions
import com.google.mlkit.vision.codescanner.GmsBarcodeScanning
import android.content.Context
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugins.GeneratedPluginRegistrant

/// يفتح ماسح الباركود الرسمي من جوجل (Google Code Scanner).
///
/// سبب استعماله بدل كاميرا داخل التطبيق: هو ماسح جوجل نفسه — واجهة موحّدة
/// بالزوايا الملوّنة، تركيز وإضاءة وتقريب تلقائي، ولا يحتاج صلاحية الكاميرا
/// لأن خدمات جوجل هي التي تفتحها نيابةً عن التطبيق.
///
/// لكن وحدته تُنزَّل من خدمات جوجل، ولا تصل تلقائياً حين يُثبَّت التطبيق من
/// ملف APK مباشرةً (لا عبر متجر Play). لذلك نتحقّق من توفّرها أولاً ونُبلغ
/// Flutter فوراً إن غابت، فينتقل إلى كاميرا التطبيق بلا انتظار.
class MainActivity : FlutterActivity() {

    private val channel = "taha.boutique/code_scanner"

    /// الرسائل التلقائية (انظر SmsChannel).
    private val sms by lazy { SmsChannel(this) }

    private val scannerOptions: GmsBarcodeScannerOptions by lazy {
        GmsBarcodeScannerOptions.Builder()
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
    }

    private val scanner: GmsBarcodeScanner by lazy {
        GmsBarcodeScanning.getClient(this, scannerOptions)
    }

    /// هذه الواجهة تعمل على المحرّك المحفوظ (الهاتف المرسل).
    private var ownEngine = false

    /// على الهاتف المرسل فقط: محرّك محفوظ خارج الواجهة، فإغلاق التطبيق من
    /// قائمة التطبيقات لا يوقف إرسال الرسائل. بقية الأجهزة (null) تُقلع
    /// وتُغلق بالطريقة العادية.
    override fun provideFlutterEngine(context: Context): FlutterEngine? {
        val cache = FlutterEngineCache.getInstance()
        if (!cache.contains(ENGINE) && !SmsKeepAliveService.isSenderPhone(context)) return null
        ownEngine = true
        return cache.get(ENGINE) ?: FlutterEngine(context.applicationContext, null, false).also {
            GeneratedPluginRegistrant.registerWith(it)
            cache.put(ENGINE, it)
        }
    }

    override fun shouldDestroyEngineWithHost(): Boolean =
        if (ownEngine) !SmsKeepAliveService.running
        else super.shouldDestroyEngineWithHost()

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        super.cleanUpFlutterEngine(flutterEngine)
        if (ownEngine && shouldDestroyEngineWithHost()) FlutterEngineCache.getInstance().remove(ENGINE)
    }

    override fun onStart() {
        super.onStart()
        SmsKeepAliveService.ensure(this)
    }

    private companion object {
        const val ENGINE = "main"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // نطلب تنزيل وحدة الماسح مبكّراً في الخلفية، فتكون جاهزة عند أول
        // استعمال بدل أن ينتظر البائع أمام الزبونة.
        requestModuleInBackground()

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "scan" -> startScan(result)
                    "isAvailable" -> checkAvailability(result)
                    else -> result.notImplemented()
                }
            }

        // إرسال الرسائل التلقائية من شريحة هذا الهاتف.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SmsChannel.NAME)
            .setMethodCallHandler(sms)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        sms.onRequestPermissionsResult(requestCode)
    }

    private fun requestModuleInBackground() {
        try {
            val request = ModuleInstallRequest.newBuilder()
                .addApi(scanner)
                .build()
            ModuleInstall.getClient(this).installModules(request)
        } catch (_: Throwable) {
            // غياب خدمات جوجل ليس خطأً قاتلاً — كاميرا التطبيق تكفي.
        }
    }

    /// هل وحدة الماسح جاهزة على هذا الجهاز؟
    private fun checkAvailability(result: MethodChannel.Result) {
        try {
            ModuleInstall.getClient(this)
                .areModulesAvailable(scanner)
                .addOnSuccessListener { response ->
                    result.success(response.areModulesAvailable())
                }
                .addOnFailureListener { result.success(false) }
        } catch (_: Throwable) {
            result.success(false)
        }
    }

    private fun startScan(result: MethodChannel.Result) {
        var replied = false
        fun reply(block: () -> Unit) {
            if (!replied) {
                replied = true
                block()
            }
        }

        try {
            scanner.startScan()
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
        } catch (e: Throwable) {
            reply { result.error("scan_failed", e.message, null) }
        }
    }
}
