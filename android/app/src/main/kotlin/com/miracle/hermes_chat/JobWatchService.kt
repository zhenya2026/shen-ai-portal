package com.miracle.hermes_chat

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
import android.util.Base64
import androidx.core.app.NotificationCompat
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

/**
 * 低功耗常驻：Hermes 思考期间前台服务保活，15 秒轮询一次服务器任务；
 * 完成且 App 不在前台时发系统通知。任务结束即停，不长期耗电。
 * 清后台后进程被杀则服务随之消失，靠 App 重开时恢复轮询接上结果。
 */
class JobWatchService : Service() {
    @Volatile private var watching = false
    private var thread: Thread? = null

    companion object {
        const val CHANNEL_ID = "hermes_job_watch"
        const val NOTIF_ID = 77001
        @Volatile var appForeground = false

        fun start(context: Context, base: String, user: String, pass: String, jobId: String) {
            try {
                val intent = Intent(context, JobWatchService::class.java).apply {
                    putExtra("base", base)
                    putExtra("user", user)
                    putExtra("pass", pass)
                    putExtra("jobId", jobId)
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (_: Exception) {}
        }

        fun stop(context: Context) {
            try {
                context.stopService(Intent(context, JobWatchService::class.java))
            } catch (_: Exception) {}
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val base = intent?.getStringExtra("base")?.trimEnd('/') ?: ""
        val user = intent?.getStringExtra("user") ?: ""
        val pass = intent?.getStringExtra("pass") ?: ""
        val jobId = intent?.getStringExtra("jobId") ?: ""
        try {
            if (Build.VERSION.SDK_INT >= 34) {
                startForeground(NOTIF_ID, buildNotification(), ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
            } else {
                startForeground(NOTIF_ID, buildNotification())
            }
        } catch (_: Exception) {
            stopSelf()
            return START_NOT_STICKY
        }
        if (base.isEmpty() || jobId.isEmpty()) {
            stopSelf()
            return START_NOT_STICKY
        }
        watching = true
        thread?.interrupt()
        thread = Thread {
            val deadline = System.currentTimeMillis() + 60 * 60 * 1000L
            while (watching && System.currentTimeMillis() < deadline) {
                try {
                    val conn = URL("$base/jobs/$jobId").openConnection() as HttpURLConnection
                    conn.connectTimeout = 15000
                    conn.readTimeout = 15000
                    val auth = Base64.encodeToString("$user:$pass".toByteArray(), Base64.NO_WRAP)
                    conn.setRequestProperty("Authorization", "Basic $auth")
                    if (conn.responseCode in 200..299) {
                        val job = JSONObject(conn.inputStream.bufferedReader().readText())
                            .optJSONObject("job")
                        val status = job?.optString("status") ?: ""
                        if (status == "done" || status == "error") {
                            if (!appForeground) {
                                val body = if (status == "done") {
                                    job?.optString("content")?.take(200) ?: "回复已完成"
                                } else {
                                    "任务失败：" + (job?.optString("error") ?: "")
                                }
                                HermesNotify.show(applicationContext, 77002, "神 · Hermes 回复完成", body)
                            }
                            break
                        }
                        if (status == "cancelled") break
                    } else if (conn.responseCode == 404) {
                        break
                    }
                } catch (_: Exception) {
                    // 网络抖动：继续低频轮询，服务器任务不受影响。
                }
                try {
                    Thread.sleep(15000)
                } catch (_: InterruptedException) {
                    break
                }
            }
            stopSelf()
        }.apply { isDaemon = true; start() }
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        watching = false
        thread?.interrupt()
        super.onDestroy()
    }

    private fun buildNotification(): Notification {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (manager.getNotificationChannel(CHANNEL_ID) == null) {
                manager.createNotificationChannel(
                    NotificationChannel(CHANNEL_ID, "Hermes 思考中", NotificationManager.IMPORTANCE_LOW)
                        .apply { description = "Hermes 回复期间保活，完成时提醒" }
                )
            }
        }
        val intent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pending = PendingIntent.getActivity(
            this, NOTIF_ID, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle("神")
            .setContentText("Hermes 正在思考…")
            .setOngoing(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setContentIntent(pending)
            .build()
    }
}
