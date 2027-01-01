package com.byahe365.byahe_customer

import android.app.NotificationChannel
import android.app.NotificationManager
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createChannels()
    }

    // Push channels used by notify-send: "byahe_alert" (loud: new job, new
    // order, cancelled job) and "byahe_updates" (order updates, chat).
    // Both pop up on the screen. Android never lets an app raise a channel
    // later, so "byahe_default" (silent in the tray) was replaced (B365-104).
    private fun createChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java) ?: return
        val alert = NotificationChannel(
            "byahe_alert", "Urgent alerts", NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "New jobs, new orders and cancelled jobs"
            enableVibration(true)
            vibrationPattern = longArrayOf(0, 400, 200, 400, 200, 400)
            setSound(
                RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM),
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION_EVENT)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
            )
        }
        val normal = NotificationChannel(
            "byahe_updates", "Order updates", NotificationManager.IMPORTANCE_HIGH,
        ).apply { description = "Order status and chat messages" }
        manager.createNotificationChannels(listOf(alert, normal))
        manager.deleteNotificationChannel("byahe_default")
    }
}
