package com.twokages.unhand

import android.accessibilityservice.AccessibilityService
import android.content.Intent
import android.graphics.PixelFormat
import android.os.Build
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityWindowInfo
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.seconds
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

/** So long after the last command the Stop bar stays, and the screen with it: the AI may only be thinking. */
private val REST = 30.seconds

/**
 * What Android lets read the screen and touch it. It also draws the Stop bar over the other apps while an AI works.
 * It does nothing by itself: the commands come through [Connector].
 */
class ControlService : AccessibilityService() {
    private val scope = MainScope()
    private var bar: StopBar? = null
    private val windows by lazy { getSystemService(WindowManager::class.java) }

    override fun onServiceConnected() {
        connector.service.value = this
        // The owner turned it on from the app: back to there, without having to find the way.
        if (connector.isAwaited) startActivity(Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        connector.isAwaited = false
        scope.launch {
            combine(connector.line.work, connector.isAllowed) { work, allowed -> work.takeIf { allowed } }.collectLatest { work ->
                if (work != null && (work.ended == 0L || bar != null)) show(work.client) else return@collectLatest hide()
                if (work.ended != 0L) {
                    // After a command of the app itself, as in its test, no AI is there to stop.
                    if (work.client != getString(R.string.common_app)) delay(REST)
                    hide()
                }
            }
        }
    }

    private fun show(client: String) {
        val bar = bar ?: StopBar(this) { connector.allow(false) }.also {
            // Only so large as the bar, so that everything around it stays free to touch.
            val place = WindowManager.LayoutParams(
                WindowManager.LayoutParams.WRAP_CONTENT, WindowManager.LayoutParams.WRAP_CONTENT,
                WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON, PixelFormat.TRANSLUCENT,
            )
            place.gravity = Gravity.TOP or Gravity.CENTER_HORIZONTAL
            try {
                windows.addView(it, place)
            } catch (_: WindowManager.BadTokenException) {
                return // the owner is just switching the service off
            }
            bar = it
        }
        bar.show(client)
    }

    private fun hide() {
        bar?.let(windows::removeView)
        bar = null
    }

    /** Nothing is to happen before the owner can see it, and stop it. */
    suspend fun barShown() = untilBar(isShown = true)

    private suspend fun untilBar(isShown: Boolean) {
        withTimeoutOrNull(1.seconds) {
            while (getWindows().any { it.type == AccessibilityWindowInfo.TYPE_ACCESSIBILITY_OVERLAY } != isShown) delay(30.milliseconds)
        }
    }

    /**
     * Does something with the Stop bar out of the way: it must not be in a picture, nor take a touch meant for the app
     * below. [strokes]: only needed if one of them comes near it.
     */
    suspend fun <T> withoutBar(strokes: List<Stroke>? = null, act: suspend () -> T): T {
        val bar = bar?.takeIf { strokes == null || strokes.any(it::isInTheWayOf) } ?: return act()
        withContext(Dispatchers.Main) { bar.visibility = View.GONE }
        try {
            untilBar(isShown = false)
            delay(70.milliseconds) // until Android has drawn the screen without it
            return act()
        } finally {
            withContext(NonCancellable + Dispatchers.Main) { bar.visibility = View.VISIBLE }
        }
    }

    /** Does something while a window of this app, which nobody sees, has the focus. */
    suspend fun <T> withFocus(act: () -> T): T = withContext(Dispatchers.Main) {
        val hasFocus = CompletableDeferred<Unit>()
        val view = object : View(this@ControlService) {
            override fun onWindowFocusChanged(hasWindowFocus: Boolean) {
                if (hasWindowFocus) hasFocus.complete(Unit)
            }
        }
        windows.addView(view, WindowManager.LayoutParams(1, 1, WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY, WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL, PixelFormat.TRANSLUCENT))
        try {
            withTimeoutOrNull(2.seconds) { hasFocus.await() } ?: throw Failure("Android did not show the clipboard.")
            act()
        } finally {
            windows.removeView(view)
        }
    }

    /** Android remembers the views it handed out, and does not notice one that only fades in. */
    fun forgetViews() {
        if (Build.VERSION.SDK_INT >= 33) clearCache() else serviceInfo = serviceInfo // which does the same
    }

    override fun onUnbind(intent: Intent?): Boolean {
        connector.service.value = null
        hide()
        scope.cancel()
        return super.onUnbind(intent)
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent) = Unit

    override fun onInterrupt() = Unit
}
