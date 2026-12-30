package com.twokages.phoneconnector.ui

import androidx.annotation.DrawableRes
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.twokages.phoneconnector.R

// The components of design/DESIGN.md, section 8.

private val EASE = CubicBezierEasing(0.2f, 0f, 0f, 1f)

// What the owner will see elsewhere, drawn before it comes. The text beside it says the same, so TalkBack leaves it out.

@Composable
fun Drawn(content: @Composable ColumnScope.() -> Unit) = Column(
    Modifier.padding(top = 10.dp).fillMaxWidth().background(colors.raised, RoundedCornerShape(14.dp)).padding(10.dp).clearAndSetSemantics {},
    Arrangement.spacedBy(6.dp), content = content,
)

/** A row of that page. [isSwitch]: with a switch that is on. */
@Composable
fun DrawnRow(name: String, value: String? = null, @DrawableRes icon: Int? = null, isSwitch: Boolean = false) = Row(
    Modifier.fillMaxWidth().background(colors.surface, RoundedCornerShape(12.dp)).heightIn(min = 40.dp).padding(horizontal = 12.dp, vertical = 7.dp),
    Arrangement.spacedBy(10.dp), Alignment.CenterVertically,
) {
    Text(name, if (value == null) Modifier.weight(1f) else Modifier, style = Type.detail)
    if (value != null) Text(value, Modifier.weight(1f), style = Type.detail, color = colors.ink3, textAlign = TextAlign.End, maxLines = 1, overflow = TextOverflow.Ellipsis)
    if (icon != null) Icon(painterResource(icon), null, Modifier.size(18.dp), colors.ink)
    if (isSwitch) Box(Modifier.size(42.dp, 26.dp).background(colors.liveFill, CircleShape).padding(3.dp), Alignment.CenterEnd) { Box(Modifier.size(20.dp).background(colors.onLive, CircleShape)) }
}

/** A question of Android, with the answer to choose marked: the first of [answers]. [isStacked]: one below the other, as Android has them there. */
@Composable
fun DrawnAsk(question: String, answers: List<String>, isStacked: Boolean = false) = Drawn {
    Column(Modifier.fillMaxWidth().background(colors.surface, RoundedCornerShape(12.dp)).padding(12.dp), Arrangement.spacedBy(10.dp)) {
        Text(question, style = Type.detail.copy(fontWeight = Type.strong.fontWeight))
        val answer: @Composable (Int, Modifier) -> Unit = { i, modifier ->
            Text(
                answers[i], modifier.background(if (i == 0) colors.ink else colors.raised, CircleShape).padding(vertical = 6.dp),
                style = Type.detail.copy(fontWeight = Type.strong.fontWeight), color = if (i == 0) colors.onInk else colors.ink2, textAlign = TextAlign.Center,
            )
        }
        if (isStacked) Column(verticalArrangement = Arrangement.spacedBy(6.dp)) { answers.indices.forEach { answer(it, Modifier.fillMaxWidth()) } }
        else Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) { answers.indices.reversed().forEach { answer(it, Modifier.weight(1f)) } }
    }
}

// Pages

/** A page that scrolls below its bar. [dock]: pinned to the bottom. */
@Composable
fun Page(bar: @Composable () -> Unit, dock: (@Composable ColumnScope.() -> Unit)? = null, align: Alignment.Vertical = Alignment.Top, content: LazyListScope.() -> Unit) {
    val page = colors.page
    val end = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    Column(Modifier.background(page).statusBarsPadding()) {
        bar()
        Box(Modifier.weight(1f)) {
            LazyColumn(
                Modifier.fillMaxWidth().fillMaxHeight(), verticalArrangement = Arrangement.spacedBy(12.dp, align),
                contentPadding = PaddingValues(start = 20.dp, end = 20.dp, top = 4.dp, bottom = 24.dp + if (dock == null) end else 0.dp), content = content,
            )
            if (dock != null) Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth().height(24.dp).background(Brush.verticalGradient(listOf(page.copy(alpha = 0f), page))))
        }
        if (dock != null) Column(Modifier.padding(start = 20.dp, end = 20.dp, bottom = 12.dp + end), verticalArrangement = Arrangement.spacedBy(4.dp), content = dock)
    }
}

@Composable
fun Bar(title: String, subtitle: String? = null, back: () -> Unit, end: @Composable RowScope.() -> Unit = {}) {
    Row(Modifier.fillMaxWidth().height(64.dp).padding(start = 6.dp, end = 8.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
        RoundButton(R.drawable.ic_arrow_back, stringResource(R.string.common_back), back)
        Column(Modifier.weight(1f)) {
            Text(title, Modifier.semantics { heading() }, style = Type.headline, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (subtitle != null) Text(subtitle, style = Type.label.copy(fontWeight = Type.body.fontWeight), color = colors.ink3)
        }
        end()
    }
}

@Composable
fun Section(title: String, color: Color = colors.ink3) = Text(title, Modifier.padding(start = 4.dp, top = 16.dp).semantics { heading() }, style = Type.label, color = color)

@Composable
fun Footer(text: String, isCentred: Boolean = false) =
    Text(text, Modifier.fillMaxWidth().padding(horizontal = 4.dp), style = Type.detail, color = colors.ink3, textAlign = if (isCentred) TextAlign.Center else null)

/** The sentence at the top of a page. */
@Composable
fun Title(text: String) = Text(text, Modifier.padding(vertical = 6.dp).semantics { heading() }, style = Type.title)

@Composable
fun Card(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) =
    Surface(modifier.fillMaxWidth(), RoundedCornerShape(22.dp), colors.surface, colors.ink, border = BorderStroke(1.dp, colors.hairline)) { Column(content = content) }

// Buttons

enum class Look { PRIMARY, SECONDARY, PLAIN }

@Composable
fun BigButton(
    text: String, modifier: Modifier = Modifier, look: Look = Look.PRIMARY, isSmall: Boolean = false, isEnabled: Boolean = true,
    isBusy: Boolean = false, @DrawableRes icon: Int? = null, onCard: Boolean = false, onClick: () -> Unit,
) {
    val touch = remember { MutableInteractionSource() }
    val isPressed by touch.collectIsPressedAsState()
    val pressed by animateFloatAsState(if (isPressed) 1f else 0f, tween(120, easing = EASE), label = "pressed")
    val (fill, ink) = when (look) {
        Look.PRIMARY -> colors.ink to colors.onInk
        Look.SECONDARY -> (if (onCard) colors.surface else colors.raised) to colors.ink
        Look.PLAIN -> Color.Transparent to colors.ink
    }
    Row(
        modifier.scale(1 - 0.02f * pressed).alpha(if (isEnabled) 1 - (if (look == Look.PLAIN) 0.4f else 0.12f) * pressed else 0.35f)
            .clip(CircleShape).background(fill).clickable(touch, null, isEnabled && !isBusy, role = Role.Button, onClick = onClick)
            .heightIn(min = if (isSmall) 40.dp else if (look == Look.PLAIN) 48.dp else 52.dp).padding(horizontal = if (isSmall) 16.dp else 22.dp, vertical = 8.dp),
        Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), Alignment.CenterVertically,
    ) {
        if (icon != null) Icon(painterResource(icon), null, Modifier.size(18.dp), ink)
        if (isBusy) CircularProgressIndicator(Modifier.size(20.dp), ink, 2.5.dp, ink.copy(alpha = 0.3f)) else Text(text, style = Type.button, color = ink, textAlign = TextAlign.Center)
    }
}

/** 48 to touch, whatever [size] it is drawn in. */
@Composable
fun RoundButton(@DrawableRes icon: Int, label: String, onClick: () -> Unit, modifier: Modifier = Modifier, fill: Color = Color.Transparent, size: Dp = 48.dp) =
    Box(modifier.size(size).clip(CircleShape).background(fill).clickable(role = Role.Button, onClick = onClick), Alignment.Center) {
        Icon(painterResource(icon), label, Modifier.size(if (size < 48.dp) 18.dp else 22.dp), colors.ink)
    }

/** Asks before something is lost. */
@Composable
fun Ask(title: String, body: String, yes: String, onNo: () -> Unit, onYes: () -> Unit) = AlertDialog(
    onDismissRequest = onNo, containerColor = colors.surface,
    title = { Text(title) }, text = { Text(body) },
    dismissButton = { TextButton(onNo) { Text(stringResource(R.string.common_cancel)) } },
    confirmButton = { TextButton(onYes) { Text(yes, color = colors.fail) } },
)

// The line

enum class Node { LIVE, PASSED, BUSY, WAIT, FAIL, OFF, NEXT, CURRENT, UNKNOWN }

enum class Rail { NONE, PLAIN, LIVE, CUT }

/** A part of the line: a node on the rail, with what it stands for beside it. [top], [bottom]: the line above and below the node. */
@Composable
fun Part(node: @Composable () -> Unit, top: Rail, bottom: Rail, lead: Dp = 14.dp, content: @Composable ColumnScope.() -> Unit) {
    Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min)) {
        Column(Modifier.width(24.dp).fillMaxHeight(), horizontalAlignment = Alignment.CenterHorizontally) {
            Segment(top, Modifier.height(lead))
            node()
            Segment(bottom, Modifier.weight(1f))
        }
        Column(Modifier.padding(start = 14.dp, top = lead, bottom = 6.dp).weight(1f), content = content)
    }
}

/** Where it goes on, it grows downward. Where it is cut, it is so at once: stopping must look immediate. */
@Composable
private fun Segment(rail: Rail, modifier: Modifier) {
    val (live, cut, plain) = Triple(colors.liveFill, colors.outline, colors.hairline)
    val grown = remember { Animatable(if (rail == Rail.LIVE) 1f else 0f) }
    LaunchedEffect(rail) {
        if (rail == Rail.LIVE) grown.animateTo(1f, tween(420, easing = CubicBezierEasing(0.3f, 0f, 0f, 1f))) else grown.snapTo(0f)
    }
    Box(modifier.width(2.dp).drawBehind {
        val x = size.width / 2
        when (rail) {
            Rail.NONE -> {}
            Rail.PLAIN -> drawLine(plain, Offset(x, 0f), Offset(x, size.height), size.width)
            else -> {
                if (grown.value < 1) drawLine(cut, Offset(x, 0f), Offset(x, size.height), size.width, pathEffect = PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 4.dp.toPx())))
                drawLine(live, Offset(x, 0f), Offset(x, size.height * grown.value), size.width)
            }
        }
    })
}

/** [number]: for a step. [calls]: when it goes up, a ring leaves the dot, once. */
@Composable
fun NodeMark(node: Node, number: Int = 0, calls: Int = 0) {
    val c = colors
    Box(Modifier.size(24.dp), Alignment.Center) {
        when (node) {
            Node.LIVE -> {
                Touch(calls)
                Ring(c.liveFill) { Box(Modifier.size(10.dp).background(c.liveFill, CircleShape)) }
            }
            Node.PASSED -> Disc(c.liveFill, R.drawable.ic_check, c.onLive)
            Node.FAIL -> Disc(c.fail, R.drawable.ic_close, c.surface)
            Node.BUSY -> CircularProgressIndicator(Modifier.size(20.dp), c.ink2, 2.5.dp, c.hairline)
            Node.WAIT -> Ring(c.wait) { Sign("!", c.wait) }
            Node.OFF -> Ring(c.outline) {}
            Node.NEXT -> Ring(c.outline) { Sign("$number", c.ink2) }
            Node.CURRENT -> Ring(c.ink) { Sign("$number", c.ink) }
            Node.UNKNOWN -> Ring(c.outline) { Sign("?", c.ink2) }
        }
    }
}

/** A call on the line. */
@Composable
fun Dot(color: Color) = Box(Modifier.size(24.dp), Alignment.Center) { Box(Modifier.size(8.dp).background(color, CircleShape)) }

@Composable
private fun Ring(color: Color, content: @Composable () -> Unit) = Box(Modifier.size(22.dp).border(2.dp, color, CircleShape), Alignment.Center) { content() }

@Composable
private fun Disc(fill: Color, @DrawableRes icon: Int, ink: Color) =
    Box(Modifier.size(22.dp).background(fill, CircleShape), Alignment.Center) { Icon(painterResource(icon), null, Modifier.size(18.dp), ink) }

@Composable
private fun Sign(text: String, color: Color) = Text(text, style = Type.stamp.copy(fontFamily = Type.label.fontFamily, fontWeight = Type.title.fontWeight), color = color)

@Composable
private fun Touch(calls: Int) {
    val color = colors.liveFill
    val way = remember { Animatable(1f) }
    var seen by remember { mutableStateOf(calls) }
    LaunchedEffect(calls) {
        if (calls == seen) return@LaunchedEffect
        seen = calls
        way.snapTo(0f)
        way.animateTo(1f, tween(700, easing = CubicBezierEasing(0f, 0f, 0.2f, 1f)))
    }
    Box(Modifier.size(22.dp).drawBehind {
        if (way.value < 1) drawCircle(color.copy(alpha = 0.5f * (1 - way.value)), size.minDimension / 2 * (1 + 1.2f * way.value), style = Stroke(2.dp.toPx()))
    })
}

/** How something is doing, below its name: in its colour, with the reason and what helps. */
@Composable
fun State(node: Node, state: String, detail: String? = null, fix: String? = null, onFix: () -> Unit = {}) {
    val color by animateColorAsState(
        when (node) {
            Node.LIVE, Node.PASSED -> colors.live
            Node.WAIT -> colors.wait
            Node.FAIL -> colors.fail
            else -> colors.ink2
        }, tween(220, easing = EASE), label = "state",
    )
    Text(state, Modifier.padding(top = 2.dp), style = Type.strong, color = color)
    if (detail != null) Text(detail, Modifier.padding(top = 2.dp), style = Type.detail, color = colors.ink2)
    if (fix != null) BigButton(fix, Modifier.padding(top = 10.dp), Look.SECONDARY, isSmall = true, onClick = onFix)
}

/** The steps of the setup, as a small line without words. */
@Composable
fun StepsMark(step: Int, total: Int, modifier: Modifier = Modifier) = Row(modifier, Arrangement.Center, Alignment.CenterVertically) {
    for (n in 1..total) {
        if (n > 1) Box(Modifier.size(22.dp, 2.dp).background(if (n <= step) colors.liveFill else colors.hairline))
        when {
            n < step -> Box(Modifier.size(8.dp).background(colors.liveFill, CircleShape))
            n == step -> Box(Modifier.size(12.dp).border(2.5.dp, colors.ink, CircleShape))
            else -> Box(Modifier.size(8.dp).border(1.5.dp, colors.outline, CircleShape))
        }
    }
}

/** A step to follow. [isSentence]: its title is one. [isDone]: null, if the app can't tell. */
@Composable
fun Step(number: Int, count: Int, title: String, detail: String? = null, isSentence: Boolean = false, isDone: Boolean? = null, content: @Composable () -> Unit = {}) {
    val rail = if (isDone == true) Rail.LIVE else Rail.PLAIN
    val node = if (isDone == true) Node.PASSED else if (isDone == false && number == 1) Node.CURRENT else Node.NEXT
    Part({ NodeMark(node, number) }, if (number == 1) Rail.NONE else rail, if (number == count) Rail.NONE else rail) {
        Text(title, style = if (isSentence) Type.body else Type.headline)
        if (detail != null) Text(detail, Modifier.padding(top = 2.dp), style = Type.detail, color = colors.ink2)
        content()
    }
}

// Rows and notes

@Composable
fun Entry(
    title: String, @DrawableRes icon: Int? = null, detail: String? = null, value: String? = null, isFirst: Boolean = false, isEnabled: Boolean = true, isStrong: Boolean = false, isSmall: Boolean = false,
    @DrawableRes end: Int? = R.drawable.ic_chevron_right, modifier: Modifier = Modifier, onClick: (() -> Unit)? = null,
) {
    val line = colors.hairline
    val inset = if (icon != null) 50.dp else 16.dp
    Row(
        modifier.fillMaxWidth().then(if (onClick != null) Modifier.clickable(isEnabled, onClick = onClick) else Modifier)
            .drawBehind { if (!isFirst) drawLine(line, Offset(inset.toPx(), 0f), Offset(size.width, 0f), 1.dp.toPx()) }
            .alpha(if (isEnabled) 1f else 0.4f).defaultMinSize(minHeight = 54.dp).padding(horizontal = 16.dp, vertical = 13.dp),
        Arrangement.spacedBy(14.dp), Alignment.CenterVertically,
    ) {
        if (icon != null) Icon(painterResource(icon), null, Modifier.size(20.dp), colors.ink)
        Column(Modifier.weight(1f)) {
            Text(title, style = if (isStrong) Type.strong else if (isSmall) Type.detail else Type.body)
            if (detail != null) Text(detail, style = Type.detail, color = colors.ink2)
        }
        if (value != null) Text(value, style = Type.body, color = colors.ink3)
        if (onClick != null && end != null) Icon(painterResource(end), null, Modifier.size(20.dp), colors.ink3)
    }
}

enum class Tone { NEUTRAL, LIVE, WAIT, FAIL }

@Composable
fun Note(
    title: String?, body: String?, tone: Tone = Tone.NEUTRAL, @DrawableRes icon: Int = R.drawable.ic_info, action: String? = null, onAction: () -> Unit = {},
    content: @Composable () -> Unit = {},
) {
    val (fill, ink) = when (tone) {
        Tone.NEUTRAL -> colors.raised to colors.ink2
        Tone.LIVE -> colors.liveSoft to colors.live
        Tone.WAIT -> colors.waitSoft to colors.wait
        Tone.FAIL -> colors.failSoft to colors.fail
    }
    Row(Modifier.fillMaxWidth().background(fill, RoundedCornerShape(14.dp)).padding(14.dp), Arrangement.spacedBy(10.dp)) {
        Icon(painterResource(icon), null, Modifier.padding(top = 1.dp).size(18.dp), ink)
        Column {
            if (title != null) Text(title, style = Type.detail.copy(fontWeight = Type.strong.fontWeight), color = colors.ink)
            if (body != null) Text(body, style = Type.detail, color = colors.ink)
            content()
            if (action != null) BigButton(action, Modifier.padding(top = 10.dp), Look.SECONDARY, isSmall = true, onCard = true, onClick = onAction)
        }
    }
}
