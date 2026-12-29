package com.byahe365.notify

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.app.Person

/**
 * The ringing notification. Android plays the phone's own ringtone and
 * vibration again and again (FLAG_INSISTENT) and follows silent mode. On a
 * locked phone the full-screen intent opens [IncomingCallActivity].
 */
object CallNotifier {
    const val CHANNEL = "byahe_calls"
    const val ACTION_OPEN_CALL = "com.byahe365.notify.OPEN_CALL"
    val VIBRATION = longArrayOf(0, 1000, 1000)
    private const val ID = 36500

    /** The call that rings now, so a late "missed" of another call is ignored. */
    @Volatile
    private var ringingId: String? = null

    fun createChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            CHANNEL, "Incoming calls", NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Rings when a rider, customer or store calls you"
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            enableVibration(true)
            vibrationPattern = VIBRATION
            setSound(
                RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE),
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
            )
        }
        context.getSystemService(NotificationManager::class.java)?.createNotificationChannel(channel)
    }

    // notify() does nothing when notifications are off; the app shows a card.
    @SuppressLint("MissingPermission")
    fun ring(context: Context, call: IncomingCall) {
        createChannel(context)
        ringingId = call.id
        val screen = PendingIntent.getActivity(
            context, 1,
            call.putInto(Intent(context, IncomingCallActivity::class.java))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_USER_ACTION),
            FLAGS,
        )
        val decline = PendingIntent.getBroadcast(
            context, 2, call.putInto(Intent(context, CallDeclineReceiver::class.java)), FLAGS,
        )
        val answer = PendingIntent.getActivity(context, 3, answerIntent(context, call), FLAGS)
        val caller = Person.Builder().setName(call.callerLabel).setImportant(true).build()
        val notification = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.byahe_ic_call)
            .setContentTitle(call.callerLabel)
            .setContentText("Call about order ${call.orderCode}")
            .setStyle(NotificationCompat.CallStyle.forIncomingCall(caller, decline, answer))
            .setCategory(NotificationCompat.CATEGORY_CALL)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setSound(RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE))
            .setVibrate(VIBRATION)
            .setContentIntent(screen)
            .setFullScreenIntent(screen, true)
            .setOngoing(true)
            .setAutoCancel(false)
            .setTimeoutAfter(call.ringMillis)
            .build()
        notification.flags = notification.flags or Notification.FLAG_INSISTENT
        NotificationManagerCompat.from(context).notify(ID, notification)
    }

    /** Stops the ringing of [callId], or of any call when it is null. */
    fun stop(context: Context, callId: String? = null) {
        if (callId != null && ringingId != null && ringingId != callId) return
        ringingId = null
        NotificationManagerCompat.from(context).cancel(ID)
        IncomingCallActivity.close()
    }

    /** Opens the app on the call and answers it. */
    fun answerIntent(context: Context, call: IncomingCall): Intent {
        val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)
        return call.putInto(Intent(ACTION_OPEN_CALL).setComponent(launch?.component))
            .putExtra("answer", true)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
    }

    private const val FLAGS = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
}
