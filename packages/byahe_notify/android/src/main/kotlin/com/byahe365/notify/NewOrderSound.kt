package com.byahe365.notify

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.ContentResolver
import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build

/** Beep, "New order, new order", beep: new orders for a store (B365-072). */
internal object NewOrderSound {
    // Same id as buildMessage in supabase/functions/_shared/fcm.ts. Android
    // never changes the sound of a channel: a new sound needs a new id.
    private const val CHANNEL = "byahe_new_order"
    private val ATTRIBUTES: AudioAttributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_NOTIFICATION_EVENT)
        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
        .build()

    fun createChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            CHANNEL, "New orders for your store", NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Says \"New order\" when a customer orders from your store"
            enableVibration(true)
            vibrationPattern = longArrayOf(0, 400, 200, 400, 200, 400)
            setSound(
                Uri.parse("${ContentResolver.SCHEME_ANDROID_RESOURCE}://${context.packageName}/${R.raw.new_order}"),
                ATTRIBUTES,
            )
        }
        context.getSystemService(NotificationManager::class.java)?.createNotificationChannel(channel)
    }

    /** While the app is open, Android shows no notification, so we play it. */
    fun play(context: Context) {
        val audio = context.getSystemService(AudioManager::class.java) ?: return
        if (audio.ringerMode != AudioManager.RINGER_MODE_NORMAL) return
        MediaPlayer.create(context, R.raw.new_order, ATTRIBUTES, audio.generateAudioSessionId())?.apply {
            setOnCompletionListener { it.release() }
            start()
        }
    }
}
