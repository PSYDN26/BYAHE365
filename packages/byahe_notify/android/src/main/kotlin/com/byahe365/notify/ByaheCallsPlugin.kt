package com.byahe365.notify

import android.Manifest
import android.app.Activity
import android.app.Application
import android.app.KeyguardManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.Ringtone
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.VibrationEffect
import android.os.Vibrator
import android.provider.Settings
import android.view.WindowManager
import androidx.core.app.NotificationManagerCompat
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import java.lang.ref.WeakReference

/** The Dart side is `CallAlerts` in lib/src/call_alerts.dart. */
class ByaheCallsPlugin :
    FlutterPlugin, ActivityAware, MethodChannel.MethodCallHandler, PluginRegistry.NewIntentListener {
    private lateinit var context: Context
    private lateinit var channel: MethodChannel
    private var binding: ActivityPluginBinding? = null
    private var opened: Map<String, Any?>? = null
    private var ringtone: Ringtone? = null

    override fun onAttachedToEngine(b: FlutterPlugin.FlutterPluginBinding) {
        context = b.applicationContext
        channel = MethodChannel(b.binaryMessenger, "byahe_notify/calls")
        channel.setMethodCallHandler(this)
        CallNotifier.createChannel(context)
        NewOrderSound.createChannel(context)
        ScreenState.watch(context)
    }

    override fun onDetachedFromEngine(b: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        stopRing()
    }

    override fun onAttachedToActivity(b: ActivityPluginBinding) {
        binding = b
        current = WeakReference(this)
        b.addOnNewIntentListener(this)
        take(b.activity.intent)
    }

    override fun onDetachedFromActivity() {
        binding?.removeOnNewIntentListener(this)
        binding = null
    }

    override fun onReattachedToActivityForConfigChanges(b: ActivityPluginBinding) = onAttachedToActivity(b)

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()

    override fun onNewIntent(intent: Intent): Boolean {
        if (!take(intent)) return false
        channel.invokeMethod("opened", null)
        return true
    }

    /** Reads "Answer" from the notification or the ring screen, once. */
    private fun take(intent: Intent?): Boolean {
        if (intent?.action != CallNotifier.ACTION_OPEN_CALL) return false
        // Opened again from the recent apps list: that call is long over.
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return false
        val call = IncomingCall.from(intent.extras) ?: return false
        // Android gives the same intent again when it rebuilds the activity.
        intent.action = Intent.ACTION_MAIN
        CallNotifier.stop(context, call.id)
        opened = mapOf("call_id" to call.id, "answer" to intent.getBooleanExtra("answer", false))
        overLockScreen(true)
        // The microphone question cannot be answered on a locked screen.
        val activity = binding?.activity
        if (activity != null && !micAllowed() && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            activity.getSystemService(KeyguardManager::class.java)?.requestDismissKeyguard(activity, null)
        }
        return true
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "configure" -> {
                context.getSharedPreferences(CallDeclineReceiver.PREFS, Context.MODE_PRIVATE).edit()
                    .putString("url", call.argument("url")).putString("key", call.argument("key")).apply()
                result.success(null)
            }
            "takeOpened" -> {
                result.success(opened)
                opened = null
            }
            "startRing" -> {
                CallNotifier.stop(context)
                startRing()
                result.success(null)
            }
            "newOrder" -> {
                NewOrderSound.play(context)
                result.success(null)
            }
            "stopRing" -> {
                CallNotifier.stop(context)
                stopRing()
                result.success(null)
            }
            // The call is over: the lock screen covers the app again.
            "callDone" -> {
                overLockScreen(false)
                result.success(null)
            }
            "status" -> result.success(status())
            "askMicrophone" -> {
                binding?.activity?.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), 36501)
                result.success(null)
            }
            "openSettings" -> {
                openSettings(call.arguments as? String)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun startRing() {
        stopRing()
        val audio = context.getSystemService(AudioManager::class.java)
        val attributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        if (audio?.ringerMode == AudioManager.RINGER_MODE_NORMAL) {
            ringtone = RingtoneManager.getRingtone(
                context, RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE),
            )?.apply {
                audioAttributes = attributes
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) isLooping = true
                play()
            }
        }
        if (audio?.ringerMode != AudioManager.RINGER_MODE_SILENT) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                vibrator()?.vibrate(VibrationEffect.createWaveform(CallNotifier.VIBRATION, 0), attributes)
            } else {
                @Suppress("DEPRECATION")
                vibrator()?.vibrate(CallNotifier.VIBRATION, 0)
            }
        }
    }

    private fun stopRing() {
        ringtone?.stop()
        ringtone = null
        vibrator()?.cancel()
    }

    @Suppress("DEPRECATION")
    private fun vibrator(): Vibrator? = context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator

    private fun overLockScreen(on: Boolean) {
        val activity = binding?.activity ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            activity.setShowWhenLocked(on)
            activity.setTurnScreenOn(on)
        } else {
            @Suppress("DEPRECATION")
            val flags = WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
            if (on) activity.window.addFlags(flags) else activity.window.clearFlags(flags)
        }
    }

    private fun micAllowed(): Boolean =
        context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED

    private fun status(): Map<String, Boolean> {
        val manager = context.getSystemService(NotificationManager::class.java)
        val channelOn = Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            manager?.getNotificationChannel(CallNotifier.CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE
        return mapOf(
            "notifications" to (NotificationManagerCompat.from(context).areNotificationsEnabled() && channelOn),
            "microphone" to micAllowed(),
            "fullScreen" to (
                Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE ||
                    manager?.canUseFullScreenIntent() == true
                ),
            "autostartBrand" to AUTOSTART_BRANDS.any { it.equals(Build.MANUFACTURER, ignoreCase = true) },
        )
    }

    private fun openSettings(page: String?) {
        val app = Uri.parse("package:${context.packageName}")
        val details = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, app)
        val wanted = when {
            page == "notifications" && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O ->
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
            page == "fullScreen" && Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE ->
                Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, app)
            else -> details
        }
        for (intent in listOf(wanted, details)) {
            try {
                context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return
            } catch (_: Exception) {
                // Some phones lack a settings page: use the app details page.
            }
        }
    }

    companion object {
        /** True while a screen of the app is in front of the person. */
        val appOnScreen: Boolean get() = ScreenState.resumed > 0

        private var current: WeakReference<ByaheCallsPlugin>? = null

        /**
         * Call before opening a running app from the ring screen. Behind the
         * lock screen, Android would hold back the new intent until unlock.
         */
        fun showOverLockScreen() {
            current?.get()?.overLockScreen(true)
        }

        /** These phones stop closed apps unless the person allows Autostart. */
        private val AUTOSTART_BRANDS = listOf(
            "xiaomi", "redmi", "poco", "oppo", "realme", "vivo", "oneplus", "huawei", "honor",
            "infinix", "tecno", "itel", "infinix mobility limited", "tecno mobile limited",
        )
    }
}

/** Counts the app's own screens in front (the ring screen does not count). */
private object ScreenState : Application.ActivityLifecycleCallbacks {
    @Volatile
    var resumed = 0
        private set
    private var watching = false

    fun watch(context: Context) {
        if (watching) return
        (context.applicationContext as? Application)?.registerActivityLifecycleCallbacks(this) ?: return
        watching = true
    }

    override fun onActivityResumed(activity: Activity) {
        if (activity !is IncomingCallActivity) resumed++
    }

    override fun onActivityPaused(activity: Activity) {
        if (activity !is IncomingCallActivity && resumed > 0) resumed--
    }

    override fun onActivityCreated(activity: Activity, state: Bundle?) = Unit
    override fun onActivityStarted(activity: Activity) = Unit
    override fun onActivityStopped(activity: Activity) = Unit
    override fun onActivitySaveInstanceState(activity: Activity, state: Bundle) = Unit
    override fun onActivityDestroyed(activity: Activity) = Unit
}
