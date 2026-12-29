package com.byahe365.notify

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log
import java.net.HttpURLConnection
import java.net.URL
import kotlin.concurrent.thread
import org.json.JSONObject

/** Rings for a call push while the app is closed or in the background. */
class CallPushReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val extras = intent.extras ?: return
        when (extras.getString("type")) {
            // On screen, the app itself shows the call and rings.
            "call" -> if (!ByaheCallsPlugin.appOnScreen) {
                IncomingCall.from(extras)?.let { CallNotifier.ring(context, it) }
            }
            "call_missed" -> CallNotifier.stop(context, extras.getString("call_id"))
        }
    }
}

/** "Decline" on the notification or the ring screen; the app stays closed. */
class CallDeclineReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val call = IncomingCall.from(intent.extras) ?: return
        CallNotifier.stop(context, call.id)
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val url = prefs.getString("url", null) ?: return
        val key = prefs.getString("key", null) ?: return
        val pending = goAsync()
        thread {
            try {
                val http = URL("$url/rest/v1/rpc/decline_call").openConnection() as HttpURLConnection
                http.requestMethod = "POST"
                http.connectTimeout = 4000
                http.readTimeout = 4000
                http.doOutput = true
                http.setRequestProperty("apikey", key)
                http.setRequestProperty("Content-Type", "application/json")
                http.setRequestProperty("Content-Profile", "food")
                val body = JSONObject().put("p_call", call.id).put("p_token", call.declineToken)
                http.outputStream.use { it.write(body.toString().toByteArray()) }
                if (http.responseCode >= 300) Log.w("ByaheCalls", "decline: HTTP ${http.responseCode}")
                http.disconnect()
            } catch (e: Exception) {
                // The call ends by itself after 45 s.
                Log.w("ByaheCalls", "decline failed", e)
            } finally {
                pending.finish()
            }
        }
    }

    companion object {
        const val PREFS = "byahe_calls"
    }
}
