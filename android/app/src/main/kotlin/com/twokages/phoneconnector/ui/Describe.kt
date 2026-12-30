package com.twokages.phoneconnector.ui

import android.content.res.Resources
import android.net.Uri
import androidx.annotation.DrawableRes
import com.twokages.phoneconnector.Call
import com.twokages.phoneconnector.R
import com.twokages.phoneconnector.TALK

/** What a call did, in words for the owner. */
fun Call.describe(res: Resources): String {
    fun arg(key: String) = args.optString(key).take(60)
    fun times(text: Int) = res.getString(text) + args.optInt("times", 1).let { if (it > 1) " × $it" else "" }
    return when (tool) {
        "phone_read" -> res.getString(R.string.did_read)
        "phone_screenshot" -> res.getString(R.string.did_screenshot)
        "phone_wait" -> when {
            arg("text").isEmpty() -> res.getString(R.string.did_waitChange)
            args.optBoolean("gone") -> res.getString(R.string.did_waitGone, arg("text"))
            else -> res.getString(R.string.did_waitText, arg("text"))
        }
        "phone_apps" -> res.getString(R.string.did_apps)
        "phone_open" -> if (arg("app").isEmpty()) res.getString(R.string.did_openPage, Uri.parse(args.optString("url")).host.orEmpty()) else res.getString(R.string.did_open, arg("app"))
        "phone_close" -> res.getString(R.string.did_close, arg("app"))
        "phone_type" -> res.getString(R.string.did_type, arg("text"))
        "phone_clipboard" -> if (arg("text").isEmpty()) res.getString(R.string.did_clipRead) else res.getString(R.string.did_clipCopy, arg("text"))
        TALK -> res.getString(R.string.did_talk_android)
        "phone_touch" -> when (arg("action")) {
            "tap" -> on?.let { return res.getString(R.string.did_tapOn, it) } ?: res.getString(R.string.did_tap)
            "double_tap" -> res.getString(R.string.did_doubleTap)
            "long_press" -> res.getString(R.string.did_hold)
            "swipe" -> res.getString(R.string.did_swipe)
            "drag" -> res.getString(R.string.did_drag)
            "scroll" -> times(R.string.did_scroll)
            "zoom_in" -> res.getString(R.string.did_zoomIn)
            "zoom_out" -> res.getString(R.string.did_zoomOut)
            else -> tool
        } + on?.let { " “$it”" }.orEmpty()
        "phone_button" -> when (arg("button")) {
            "back" -> res.getString(R.string.did_back)
            "home" -> res.getString(R.string.did_home)
            "recents" -> res.getString(R.string.did_recents)
            "notifications" -> res.getString(R.string.did_notifications)
            "control_center" -> res.getString(R.string.did_controlCenter_android)
            "volume_up" -> times(R.string.did_volumeUp)
            "volume_down" -> times(R.string.did_volumeDown)
            "lock" -> res.getString(R.string.did_lock)
            else -> tool
        }
        else -> tool
    }
}

@get:DrawableRes
val Call.icon get() = when (tool) {
    "phone_read" -> R.drawable.ic_text_snippet
    "phone_screenshot" -> R.drawable.ic_screenshot_monitor
    "phone_wait" -> R.drawable.ic_hourglass_empty
    "phone_apps", "phone_open", "phone_close" -> R.drawable.ic_apps
    "phone_touch" -> R.drawable.ic_touch_app
    "phone_button" -> R.drawable.ic_radio_button_checked
    "phone_type" -> R.drawable.ic_keyboard
    "phone_clipboard" -> R.drawable.ic_content_paste
    else -> R.drawable.ic_circle
}
