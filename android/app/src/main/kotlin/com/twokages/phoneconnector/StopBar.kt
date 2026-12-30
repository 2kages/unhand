package com.twokages.phoneconnector

import android.annotation.SuppressLint
import android.content.Context
import android.content.res.Configuration
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.LayerDrawable
import android.util.TypedValue
import android.view.Gravity
import android.widget.LinearLayout
import android.widget.TextView
import com.twokages.phoneconnector.ui.DARK
import com.twokages.phoneconnector.ui.LIGHT
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb

/** Says over every app that an AI is using the phone. A tap anywhere on it stops that. */
@SuppressLint("ViewConstructor")
class StopBar(context: Context, stop: () -> Unit) : LinearLayout(context) {
    private val isDark = resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
    private val colors = if (isDark) DARK else LIGHT
    private val label = text(colors.onInk)

    init {
        gravity = Gravity.CENTER_VERTICAL
        minimumHeight = 44.dp
        setPadding(12.dp, 5.dp, 5.dp, 5.dp)
        background = capsule(colors.ink)
        addView(android.view.View(context).apply { background = dot(colors.brand) }, LayoutParams(22.dp, 22.dp))
        addView(label, LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT).apply { marginStart = 9.dp; marginEnd = 12.dp })
        addView(text(colors.onFail).apply {
            setText(R.string.talk_stop)
            background = capsule(colors.failFill)
            gravity = Gravity.CENTER
            setPadding(9.dp, 0, 14.dp, 0)
            compoundDrawablePadding = 4.dp
            setCompoundDrawables(context.getDrawable(R.drawable.ic_stop)!!.mutate().apply { setBounds(0, 0, 18.dp, 18.dp); setTint(colors.onFail.toArgb()) }, null, null, null)
        }, LayoutParams(LayoutParams.WRAP_CONTENT, 34.dp))
        setOnClickListener { stop() }
    }

    fun show(client: String) {
        label.text = context.getString(R.string.talk_stopBar, client)
    }

    /** Whether the way of a finger touches the bar. */
    fun isInTheWayOf(stroke: Stroke): Boolean {
        val at = IntArray(2).also(::getLocationOnScreen)
        val (left, right) = minOf(stroke.from.x, stroke.to.x) to maxOf(stroke.from.x, stroke.to.x)
        val (top, bottom) = minOf(stroke.from.y, stroke.to.y) to maxOf(stroke.from.y, stroke.to.y)
        return right >= at[0] && left <= at[0] + width && bottom >= at[1] && top <= at[1] + height
    }

    private fun text(color: Color) = TextView(context).apply {
        setTextSize(TypedValue.COMPLEX_UNIT_DIP, 14f)
        typeface = resources.getFont(R.font.geist_medium)
        setTextColor(color.toArgb())
        maxLines = 1
    }

    private fun capsule(color: Color) = GradientDrawable().apply {
        cornerRadius = 999f
        setColor(color.toArgb())
    }

    /** The dot in its ring: something works. */
    private fun dot(color: Color) = LayerDrawable(arrayOf(
        capsule(Color.Transparent).apply { setStroke(2.dp, color.toArgb()) }, capsule(color),
    )).apply { setLayerInset(1, 6.dp, 6.dp, 6.dp, 6.dp) }

    private val Int.dp get() = (this * resources.displayMetrics.density).toInt()
}
