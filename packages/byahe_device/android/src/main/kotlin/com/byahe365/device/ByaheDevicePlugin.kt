package com.byahe365.device

import android.content.Context
import com.google.android.play.core.integrity.IntegrityManagerFactory
import com.google.android.play.core.integrity.StandardIntegrityException
import com.google.android.play.core.integrity.StandardIntegrityManager.PrepareIntegrityTokenRequest
import com.google.android.play.core.integrity.StandardIntegrityManager.StandardIntegrityTokenRequest
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Asks Google Play to sign that this is a real phone with this app
 * (B365-089). The answer is encrypted: only our server can read it.
 * The Dart side is lib/byahe_device.dart.
 */
class ByaheDevicePlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private lateinit var context: Context
    private lateinit var channel: MethodChannel

    override fun onAttachedToEngine(b: FlutterPlugin.FlutterPluginBinding) {
        context = b.applicationContext
        channel = MethodChannel(b.binaryMessenger, "byahe365/device")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(b: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val hash = call.argument<String>("hash")
        val project = call.argument<String>("project")?.toLongOrNull()
        if (call.method != "proof" || hash == null) return result.notImplemented()
        if (project == null) return result.error("no_project", null, null)
        try {
            IntegrityManagerFactory.createStandard(context)
                .prepareIntegrityToken(
                    PrepareIntegrityTokenRequest.builder().setCloudProjectNumber(project).build(),
                )
                .onSuccessTask { provider ->
                    provider.request(StandardIntegrityTokenRequest.builder().setRequestHash(hash).build())
                }
                .addOnSuccessListener {
                    result.success(mapOf("app" to context.packageName, "token" to it.token()))
                }
                .addOnFailureListener {
                    val code = (it as? StandardIntegrityException)?.errorCode
                    result.error(if (code == null) "play" else "play_$code", null, null)
                }
        } catch (e: Exception) {
            // No Google Play on this phone, for example.
            result.error("no_play", null, null)
        }
    }
}
