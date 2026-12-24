package com.taha.boutique.taha_boutique

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager

/// يُبقي التطبيق حيّاً على الهاتف المرسل: الشاشة مطفأة أو التطبيق في الخلفية.
///
/// بدونه يجمّد أندرويد التطبيق بعد دقائق، فلا تخرج رسالة الزبون إلا حين
/// يُفتح من جديد. لا يرسل شيئاً بنفسه: كود Flutter يبقى يعمل كما هو.
class SmsKeepAliveService : Service() {

    companion object {
        private const val CHANNEL = "sms_sender"
        private const val NOTIFICATION = 4712

        /// ما طلبه Flutter. يبقى صحيحاً حتى لو رفض أندرويد التشغيل من الخلفية.
        @Volatile
        var wanted = false
            private set

        @Volatile
        var running = false
            private set

        fun set(context: Context, on: Boolean) {
            wanted = on
            prefs(context).edit().putBoolean("sender", on).apply()
            if (on) ensure(context) else context.stopService(intent(context))
        }

        /// هل كان هذا الهاتف هو المرسل في آخر تشغيل؟ (قبل أن يبدأ Flutter)
        fun isSenderPhone(context: Context) = prefs(context).getBoolean("sender", false)

        private fun prefs(context: Context) =
            context.getSharedPreferences("sms_keep_alive", Context.MODE_PRIVATE)

        /// يُستدعى أيضاً كلما عاد التطبيق إلى الواجهة.
        fun ensure(context: Context) {
            if (!wanted || running) return
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent(context))
                } else {
                    context.startService(intent(context))
                }
            } catch (_: Throwable) {
                // ممنوع من الخلفية (أندرويد 12+): يُعاد عند فتح التطبيق.
            }
        }

        private fun intent(context: Context) =
            Intent(context, SmsKeepAliveService::class.java)
    }

    private var wakeLock: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val notification = buildNotification()
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                startForeground(
                    NOTIFICATION,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE,
                )
            } else {
                startForeground(NOTIFICATION, notification)
            }
        } catch (_: Throwable) {
            stopSelf()
            return START_NOT_STICKY
        }
        running = true
        if (!wanted) {
            // أُطفئ بين الطلب والتشغيل.
            stopSelf()
            return START_NOT_STICKY
        }
        if (wakeLock == null) {
            wakeLock = getSystemService(PowerManager::class.java)
                ?.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "taha:sms")
                ?.apply {
                    setReferenceCounted(false)
                    acquire()
                }
        }
        // بلا كود Flutter لا فائدة منه، فلا يُعاد تشغيله وحده.
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        running = false
        try {
            wakeLock?.release()
        } catch (_: Throwable) {
        }
        wakeLock = null
        super.onDestroy()
    }

    private fun buildNotification(): Notification {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(
                    CHANNEL,
                    "إرسال الرسائل التلقائية",
                    NotificationManager.IMPORTANCE_LOW,
                ),
            )
            Notification.Builder(this, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val open = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java)
                .setAction(Intent.ACTION_MAIN)
                .addCategory(Intent.CATEGORY_LAUNCHER)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        return builder
            .setContentTitle("رسائل المحل تعمل")
            .setContentText("هذا الهاتف يرسل رسائل الزبائن فور حدوثها")
            .setSmallIcon(android.R.drawable.stat_notify_chat)
            .setOngoing(true)
            .setContentIntent(open)
            .build()
    }
}
