package com.byahe365.notify

import android.content.Intent
import android.os.Bundle

/** One ringing call, as sent by `food.start_call` (all values are strings). */
data class IncomingCall(
    val id: String,
    val caller: String,
    val orderCode: String,
    val declineToken: String,
    val expiresAt: Long,
) {
    /** The app never shows names or numbers, only the role (B365-033). */
    val callerLabel: String
        get() = when (caller) {
            "rider" -> "Your rider"
            "customer" -> "Your customer"
            "store" -> "The store"
            else -> "Byahe365"
        }

    /** Time left to ring. A phone clock that is off never means "no ring". */
    val ringMillis: Long
        get() = (expiresAt - System.currentTimeMillis()).let { if (it in 1_000..MAX_RING) it else MAX_RING }

    fun putInto(intent: Intent): Intent = intent
        .putExtra("call_id", id)
        .putExtra("caller", caller)
        .putExtra("order_code", orderCode)
        .putExtra("decline_token", declineToken)
        .putExtra("expires_at", expiresAt.toString())

    companion object {
        const val MAX_RING = 45_000L

        fun from(extras: Bundle?): IncomingCall? {
            val id = extras?.getString("call_id") ?: return null
            return IncomingCall(
                id = id,
                caller = extras.getString("caller").orEmpty(),
                orderCode = extras.getString("order_code").orEmpty(),
                declineToken = extras.getString("decline_token").orEmpty(),
                expiresAt = extras.getString("expires_at")?.toLongOrNull() ?: 0L,
            )
        }
    }
}
