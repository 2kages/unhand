package com.twokages.unhand.ui

import androidx.annotation.DrawableRes
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.SubcomposeLayout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.zIndex
import com.twokages.unhand.R

// A page of the setup is a drawing, a title and a button: design/DESIGN.md, 8.6 and 10.

/**
 * [art] takes the room between the bar and the title. It is given how much smaller it has to be drawn to fit: down to
 * 0.8. If the page is still too long, the words go above the drawing and the page scrolls: what leaves the screen
 * is the end of the drawing, never the title.
 *
 * [art] null: the page has no picture yet, and begins with its words.
 * [top]: what went wrong. [extra]: below the one line, a closed question or what the page waits for.
 * [isReal]: the drawing is a thing to press, so TalkBack has to see it.
 */
@Composable
fun SetupPage(
    bar: @Composable () -> Unit, title: String, body: String? = null, top: (@Composable () -> Unit)? = null, extra: (@Composable () -> Unit)? = null,
    dock: (@Composable ColumnScope.() -> Unit)? = null, isReal: Boolean = false, art: (@Composable (shrink: Float) -> Unit)?,
) {
    val page = colors.page
    val end = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    Column(Modifier.fillMaxSize().background(page).statusBarsPadding()) {
        bar()
        BoxWithConstraints(Modifier.weight(1f).fillMaxWidth()) {
            val room = constraints.maxHeight
            val panel: @Composable () -> Unit = { Box(Modifier.background(colors.raised, RoundedCornerShape(22.dp))) }
            val drawing: @Composable (Float) -> Unit = { shrink ->
                if (art != null) Box(Modifier.padding(14.dp).then(if (isReal) Modifier else Modifier.clearAndSetSemantics {})) { art(shrink) }
            }
            SubcomposeLayout(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 20.dp)) { given ->
                val loose = Constraints(maxWidth = given.maxWidth)
                val gap = 16.dp.roundToPx()
                val last = (if (dock == null) 24.dp + end else 20.dp).roundToPx()
                val note = top?.let { subcompose("top", it).first().measure(loose) }
                val words = subcompose("words") {
                    Column(Modifier.padding(horizontal = 4.dp)) {
                        Text(title, Modifier.semantics { heading() }, style = Type.display)
                        if (body != null) Text(body, Modifier.padding(top = 10.dp), style = Type.body, color = colors.ink2)
                        if (extra != null) Box(Modifier.padding(top = 12.dp)) { extra() }
                    }
                }.first().measure(loose)
                val above = note?.let { it.height + gap } ?: 0
                val left = room - above - gap - words.height - last
                var drawn = subcompose("art") { drawing(1f) }.firstOrNull()?.measure(loose)
                if (drawn != null && drawn.height > left) {
                    val shrink = (left * 0.98f / drawn.height).coerceIn(0.8f, 1f)
                    drawn = subcompose("small") { drawing(shrink) }.first().measure(loose)
                }
                val fits = drawn != null && drawn.height <= left
                val high = if (fits) left else drawn?.height ?: 0
                val back = drawn?.let { subcompose("panel", panel).first().measure(Constraints.fixed(given.maxWidth, high)) }
                layout(given.maxWidth, if (fits) room else above + words.height + gap + high + last) {
                    note?.place(0, 0)
                    val (wordsAt, artAt) = if (fits) above + high + gap to above else above to above + words.height + gap
                    back?.place(0, artAt)
                    drawn?.place(0, artAt + (high - drawn.height) / 2)
                    words.place(0, wordsAt)
                }
            }
            if (dock != null) Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth().height(20.dp).background(Brush.verticalGradient(listOf(page.copy(alpha = 0f), page))))
        }
        if (dock != null) Column(Modifier.padding(start = 20.dp, end = 20.dp, bottom = 12.dp + end), verticalArrangement = Arrangement.spacedBy(4.dp), content = dock)
    }
}

/** Draws [content] larger or smaller, text and all. */
@Composable
fun Zoom(factor: Float, content: @Composable () -> Unit) {
    val density = LocalDensity.current
    CompositionLocalProvider(LocalDensity provides Density(density.density * factor, density.fontScale), content)
}

/** What a drawing is made of, in the order in which the owner will meet it. */
sealed interface Drawn

/** Ours: where or when the pieces below it come. */
class At(val text: String) : Drawn

/** What the owner will see outside of this app. */
class Piece(val content: @Composable ColumnScope.() -> Unit) : Drawn

/** Several pieces have numbers. Few are drawn larger, many smaller. */
@Composable
fun Pieces(drawn: List<Drawn>, shrink: Float) {
    val count = drawn.count { it is Piece }
    val zoom = shrink * when (count) {
        1, 2 -> 1.3f
        3 -> 1.2f
        4 -> 1.08f
        else -> 0.88f
    }
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        var number = 0
        for (item in drawn) when (item) {
            is At -> Zoom(shrink) { Text(item.text, Modifier.padding(start = 4.dp, top = 2.dp), style = Type.detail.copy(fontWeight = FontWeight.Medium), color = colors.ink2) }
            is Piece -> {
                number++
                // What comes first lies on top, so that its dot shows over the next piece.
                Box(Modifier.zIndex((count - number).toFloat())) {
                    Zoom(zoom) {
                        if (count == 1) Column(verticalArrangement = Arrangement.spacedBy(8.dp), content = item.content)
                        else Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                            Box(Modifier.size(22.dp).background(colors.surface, CircleShape), Alignment.Center) {
                                Text("$number", style = Type.label.copy(fontSize = 12.sp, lineHeight = 12.sp), color = colors.ink2)
                            }
                            Column(Modifier.weight(1f), Arrangement.spacedBy(8.dp), content = item.content)
                        }
                    }
                }
            }
        }
    }
}

/** Our dot, at the lower right of what to tap. [x], [y]: where its middle lies, seen from that corner. */
@Composable
fun Modifier.tap(x: Dp = (-3).dp, y: Dp = (-1).dp): Modifier {
    val color = colors.liveFill
    return zIndex(1f).drawWithContent {
        drawContent()
        val middle = Offset(size.width + x.toPx(), size.height + y.toPx())
        drawCircle(color.copy(alpha = 0.3f), 12.dp.toPx(), middle)
        drawCircle(color, 11.dp.toPx(), middle, style = Stroke(2.dp.toPx()))
    }
}

// The page of an AI is a website, not the system: drawn plainly, in the words which that page shows.

/** Buttons to tap one after the other. [isChecked]: the first is a box that gets its check. */
@Composable
fun Keys(vararg names: String, isChecked: Boolean = false) = FlowRow(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalArrangement = Arrangement.spacedBy(4.dp), itemVerticalAlignment = Alignment.CenterVertically) {
    names.forEachIndexed { i, name ->
        if (i > 0) Icon(painterResource(R.drawable.ic_chevron_right), null, Modifier.size(16.dp), colors.ink3)
        Row(Modifier.background(colors.surface, CircleShape).border(1.dp, colors.hairline, CircleShape).padding(horizontal = 12.dp, vertical = 6.dp), Arrangement.spacedBy(4.dp), Alignment.CenterVertically) {
            if (isChecked && i == 0) Icon(painterResource(R.drawable.ic_check), null, Modifier.size(16.dp), colors.ink)
            Text(name, style = Type.detail)
        }
    }
}

/** A line of a form, with what stands in it. [isTapped]: what the owner has to put there, or to choose. */
@Composable
fun Field(name: String, value: String, isTapped: Boolean = false) = Row(
    Modifier.fillMaxWidth().background(colors.surface, RoundedCornerShape(12.dp)).heightIn(min = 40.dp).padding(horizontal = 12.dp, vertical = 8.dp),
    Arrangement.spacedBy(8.dp), Alignment.CenterVertically,
) {
    Text(name, style = Type.detail)
    Box(Modifier.weight(1f), Alignment.CenterEnd) {
        Text(value, if (isTapped) Modifier.tap(2.dp, 5.dp) else Modifier, style = Type.detail, color = colors.ink2, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

/** A field without a name, which takes the address. */
@Composable
fun Bare(@DrawableRes icon: Int, value: String) = Row(
    Modifier.fillMaxWidth().tap().background(colors.surface, RoundedCornerShape(12.dp)).height(40.dp).padding(horizontal = 12.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically,
) {
    Icon(painterResource(icon), null, Modifier.size(17.dp), colors.ink3)
    Text(value, style = Type.detail, maxLines = 1, overflow = TextOverflow.Ellipsis)
}

/** What was asked of an AI, or is to be. */
@Composable
fun Asked(text: String) = Text(
    text, Modifier.fillMaxWidth().background(colors.surface, RoundedCornerShape(20.dp, 20.dp, 20.dp, 6.dp)).padding(horizontal = 18.dp, vertical = 16.dp),
    style = Type.strong.copy(fontSize = 20.sp, lineHeight = 28.sp),
)
