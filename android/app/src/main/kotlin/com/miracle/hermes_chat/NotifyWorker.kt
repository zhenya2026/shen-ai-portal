package com.miracle.hermes_chat

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.work.CoroutineWorker
import androidx.work.WorkerParameters
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import android.util.Base64

object HermesNotify {
    const val CHANNEL_ID = "hermes_tasks"

    fun ensureChannel(context: Context) {
        try {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager =
                context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (manager.getNotificationChannel(CHANNEL_ID) == null) {
                manager.createNotificationChannel(
                    NotificationChannel(
                        CHANNEL_ID,
                        "Hermes 定时任务",
                        NotificationManager.IMPORTANCE_HIGH
                    ).apply { description = "定时任务结果与余额提醒" }
                )
            }
        }
        } catch (_: Exception) {}
    }

    fun show(context: Context, id: Int, title: String, body: String, portalTid: String? = null) {
        try {
        ensureChannel(context)
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or
                Intent.FLAG_ACTIVITY_SINGLE_TOP
            if (!portalTid.isNullOrEmpty()) putExtra("portal_tid", portalTid)
            // 每次通知 intent 唯一，避免 PendingIntent 复用旧 extra。
            data = android.net.Uri.parse("hermes://notify/$id/${portalTid ?: ""}")
        }
        val pending = PendingIntent.getActivity(
            context, id, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val notification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle(title)
            .setContentText(body.take(120))
            .setStyle(NotificationCompat.BigTextStyle().bigText(body.take(2000)))
            .setAutoCancel(true)
            .setContentIntent(pending)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .build()
        val manager =
            context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.notify(id, notification)
        } catch (_: Exception) {
            // No permission / OEM quirk; in-app banner still shows.
        }
    }
}

/** Background poll: fetch pending task-result notifications, post system
 *  notifications for unseen ones. Server copies stay until the app opens
 *  and consumes them into the conversation. */
class NotifyWorker(context: Context, params: WorkerParameters) :
    CoroutineWorker(context, params) {

    override suspend fun doWork(): Result {
        val prefs = applicationContext.getSharedPreferences("hermes_notify", Context.MODE_PRIVATE)
        val base = prefs.getString("base", "") ?: ""
        val user = prefs.getString("user", "") ?: ""
        val pass = prefs.getString("pass", "") ?: ""
        if (base.isEmpty() || pass.isEmpty()) return Result.success()
        return try {
            val conn = URL("$base/notifications").openConnection() as HttpURLConnection
            conn.connectTimeout = 15000
            conn.readTimeout = 15000
            val auth = Base64.encodeToString("$user:$pass".toByteArray(), Base64.NO_WRAP)
            conn.setRequestProperty("Authorization", "Basic $auth")
            if (conn.responseCode !in 200..299) return Result.retry()
            val text = conn.inputStream.bufferedReader().readText()
            val items = JSONObject(text).optJSONArray("notifications")
            val seen = prefs.getStringSet("seen", emptySet())?.toMutableSet() ?: mutableSetOf()
            if (items != null) {
                for (i in 0 until items.length()) {
                    val item = items.optJSONObject(i) ?: continue
                    val id = item.optString("id")
                    if (id.isEmpty() || seen.contains(id)) continue
                    seen.add(id)
                    HermesNotify.show(
                        applicationContext,
                        id.hashCode(),
                        item.optString("title", "Hermes 定时任务"),
                        item.optString("body", "")
                    )
                }
            }
            // Keep the seen set bounded.
            val trimmed = if (seen.size > 200) seen.toList().takeLast(200).toSet() else seen
            prefs.edit().putStringSet("seen", trimmed).apply()
            Result.success()
        } catch (_: Exception) {
            Result.retry()
        }
    }
}
