package com.taha.boutique.taha_boutique

import android.Manifest
import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.telephony.SmsManager
import android.telephony.SubscriptionManager
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/// إرسال الرسائل التلقائية من شريحة هذا الهاتف (قناة `taha.boutique/sms`).
///
/// - hasPermission / requestPermission: صلاحية SEND_SMS (ومعها READ_PHONE_STATE
///   لمعرفة الشرائح).
/// - sims: الشرائح المفعّلة، المعرّف ← «SIM 1 • اسم الشبكة».
/// - send: يرسل ولا يرد إلا بعد أن يؤكّد الهاتف خروج كل الأجزاء، أو بعد دقيقة
///   بلا تأكيد (no_report: قد تكون خرجت؛ Flutter لا يعيدها تلقائياً).
class SmsChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {

    companion object {
        const val NAME = "taha.boutique/sms"
        private const val PERMISSION_REQUEST = 4711
        private const val REPORT_TIMEOUT_MS = 60_000L
    }

    /// الإرسال لا يحتاج الواجهة: يعمل وهي مغلقة.
    private val app: Context = activity.applicationContext

    private var pendingPermission: MethodChannel.Result? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "hasPermission" -> result.success(hasSmsPermission())
            "requestPermission" -> requestPermission(result)
            "keepAlive" -> {
                SmsKeepAliveService.set(app, call.argument<Boolean>("on") == true)
                result.success(null)
            }
            "allowInBackground" -> {
                allowInBackground()
                result.success(null)
            }
            "sims" -> result.success(listSims())
            "send" -> send(
                call.argument<String>("phone") ?: "",
                call.argument<String>("text") ?: "",
                call.argument<Int>("simId") ?: -1,
                result,
            )
            else -> result.notImplemented()
        }
    }

    private fun granted(permission: String) =
        app.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    private fun hasSmsPermission() = granted(Manifest.permission.SEND_SMS)

    private fun requestPermission(result: MethodChannel.Result) {
        if (hasSmsPermission() && granted(Manifest.permission.READ_PHONE_STATE)) {
            result.success(true)
            return
        }
        pendingPermission?.success(hasSmsPermission())
        pendingPermission = result
        val wanted = mutableListOf(
            Manifest.permission.SEND_SMS,
            Manifest.permission.READ_PHONE_STATE,
        )
        // إشعار «رسائل المحل تعمل» الدائم.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            wanted.add(Manifest.permission.POST_NOTIFICATIONS)
        }
        activity.requestPermissions(wanted.toTypedArray(), PERMISSION_REQUEST)
    }

    /// نافذة أندرويد: السماح بالعمل في الخلفية دون توفير البطارية.
    private fun allowInBackground() {
        try {
            val power = app.getSystemService(PowerManager::class.java) ?: return
            if (power.isIgnoringBatteryOptimizations(app.packageName)) return
            activity.startActivity(
                Intent(
                    Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                    Uri.parse("package:${app.packageName}"),
                ),
            )
        } catch (_: Throwable) {
            // بعض الهواتف لا توفّر النافذة: يبقى الإشعار الدائم كافياً غالباً.
        }
    }

    /// تستدعيها MainActivity حين يجيب المستخدم على نافذة الصلاحية.
    fun onRequestPermissionsResult(requestCode: Int) {
        if (requestCode != PERMISSION_REQUEST) return
        pendingPermission?.success(hasSmsPermission())
        pendingPermission = null
    }

    private fun listSims(): Map<String, String> {
        val out = HashMap<String, String>()
        if (!granted(Manifest.permission.READ_PHONE_STATE)) return out
        try {
            val sm = activity.getSystemService(SubscriptionManager::class.java) ?: return out
            val list = sm.activeSubscriptionInfoList ?: return out
            for (info in list) {
                val carrier = info.carrierName?.toString()?.takeIf { it.isNotBlank() }
                    ?: info.displayName?.toString() ?: ""
                out[info.subscriptionId.toString()] =
                    "SIM ${info.simSlotIndex + 1}" + if (carrier.isNotEmpty()) " • $carrier" else ""
            }
        } catch (_: Throwable) {
        }
        return out
    }

    @Suppress("DEPRECATION")
    private fun managerFor(simId: Int): SmsManager {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val base = app.getSystemService(SmsManager::class.java)
            if (simId >= 0) base.createForSubscriptionId(simId) else base
        } else {
            if (simId >= 0) SmsManager.getSmsManagerForSubscriptionId(simId)
            else SmsManager.getDefault()
        }
    }

    private fun send(phone: String, text: String, simId: Int, result: MethodChannel.Result) {
        if (!hasSmsPermission()) {
            result.error("no_permission", null, null)
            return
        }
        if (phone.isBlank() || text.isBlank()) {
            result.error("bad_input", "رقم أو نص فارغ", null)
            return
        }
        val manager = try {
            managerFor(simId)
        } catch (e: Throwable) {
            result.error("bad_sim", e.message, null)
            return
        }

        val parts = manager.divideMessage(text)
        val action = "${app.packageName}.SMS_SENT.${System.nanoTime()}"
        val handler = Handler(Looper.getMainLooper())
        var remaining = parts.size
        var failure: String? = null
        var done = false
        lateinit var receiver: BroadcastReceiver
        lateinit var timeout: Runnable

        fun finish() {
            if (done) return
            done = true
            handler.removeCallbacks(timeout)
            try {
                app.unregisterReceiver(receiver)
            } catch (_: Throwable) {
            }
            val f = failure
            if (f == null) result.success(null) else result.error(f, null, null)
        }

        receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                if (resultCode != Activity.RESULT_OK && failure == null) {
                    failure = when (resultCode) {
                        SmsManager.RESULT_ERROR_NO_SERVICE -> "no_service"
                        SmsManager.RESULT_ERROR_RADIO_OFF -> "radio_off"
                        SmsManager.RESULT_ERROR_NULL_PDU -> "null_pdu"
                        else -> "generic"
                    }
                }
                remaining--
                if (remaining <= 0) finish()
            }
        }
        timeout = Runnable {
            if (failure == null) failure = "no_report"
            finish()
        }

        val filter = IntentFilter(action)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            app.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            app.registerReceiver(receiver, filter)
        }

        val intents = ArrayList<PendingIntent>()
        for (i in parts.indices) {
            val intent = Intent(action).setPackage(app.packageName)
            intents.add(
                PendingIntent.getBroadcast(
                    app,
                    i,
                    intent,
                    PendingIntent.FLAG_ONE_SHOT or PendingIntent.FLAG_IMMUTABLE,
                ),
            )
        }

        try {
            handler.postDelayed(timeout, REPORT_TIMEOUT_MS)
            if (parts.size == 1) {
                manager.sendTextMessage(phone, null, text, intents[0], null)
            } else {
                manager.sendMultipartTextMessage(phone, null, parts, intents, null)
            }
        } catch (e: Throwable) {
            failure = "generic"
            finish()
        }
    }
}
