package com.byahe365.notify

import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.Space
import android.widget.TextView
import java.lang.ref.WeakReference

/**
 * The ring screen over the lock screen. It is native, not Flutter, so it shows
 * at once when the app was closed. Same look as CallScreen in feature_orders.
 */
class IncomingCallActivity : Activity() {
    private val handler = Handler(Looper.getMainLooper())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O_MR1) {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON,
            )
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        current = WeakReference(this)
        show(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        show(intent)
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        if (current?.get() === this) current = null
        super.onDestroy()
    }

    private fun show(intent: Intent) {
        val call = IncomingCall.from(intent.extras) ?: return finishAndRemoveTask()
        handler.removeCallbacksAndMessages(null)
        handler.postDelayed({ finishAndRemoveTask() }, call.ringMillis)
        setContentView(content(call))
    }

    private fun content(call: IncomingCall): View = LinearLayout(this).apply {
        orientation = LinearLayout.VERTICAL
        gravity = Gravity.CENTER_HORIZONTAL
        setBackgroundColor(GREEN)
        setPadding(dp(24), dp(72), dp(24), dp(72))
        addView(circle(88, 0x33FFFFFF))
        addView(text(call.callerLabel, 26f, Color.WHITE, bold = true), top(20))
        addView(text("Incoming call about order ${call.orderCode}", 16f, 0xDDFFFFFF.toInt()), top(8))
        addView(text("Your number is not shown.", 13f, 0xAAFFFFFF.toInt()), top(8))
        addView(Space(context), LinearLayout.LayoutParams(1, 0, 1f))
        addView(
            LinearLayout(context).apply {
                addView(
                    button("Decline", RED, 135f) {
                        sendBroadcast(call.putInto(Intent(context, CallDeclineReceiver::class.java)))
                    },
                    LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f),
                )
                addView(
                    button("Answer", ANSWER, 0f) {
                        ByaheCallsPlugin.showOverLockScreen()
                        startActivity(CallNotifier.answerIntent(context, call))
                        CallNotifier.stop(context, call.id)
                    },
                    LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f),
                )
            },
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT,
            ),
        )
    }

    private fun button(label: String, color: Int, turn: Float, onTap: () -> Unit): View =
        LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            contentDescription = label
            addView(circle(72, color, turn))
            addView(text(label, 14f, Color.WHITE), top(8))
            setOnClickListener { onTap() }
        }

    private fun circle(size: Int, color: Int, turn: Float = 0f): View = ImageView(this).apply {
        background = GradientDrawable().apply {
            shape = GradientDrawable.OVAL
            setColor(color)
        }
        setImageResource(R.drawable.byahe_ic_call)
        val pad = dp(size) * 3 / 10
        setPadding(pad, pad, pad, pad)
        rotation = turn
        layoutParams = LinearLayout.LayoutParams(dp(size), dp(size))
    }

    private fun text(value: String, size: Float, color: Int, bold: Boolean = false) = TextView(this).apply {
        text = value
        textSize = size
        gravity = Gravity.CENTER
        setTextColor(color)
        if (bold) setTypeface(typeface, android.graphics.Typeface.BOLD)
    }

    private fun top(margin: Int) = LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT,
    ).apply { topMargin = dp(margin) }

    private fun dp(v: Int): Int = (v * resources.displayMetrics.density).toInt()

    companion object {
        // Same values as BColors.green, danger and okText in byahe_ui.
        private val GREEN = Color.parseColor("#007D6C")
        private val RED = Color.parseColor("#D92D20")
        private val ANSWER = Color.parseColor("#166534")
        private var current: WeakReference<IncomingCallActivity>? = null

        fun close() {
            val open = current?.get() ?: return
            open.runOnUiThread { open.finishAndRemoveTask() }
        }
    }
}
