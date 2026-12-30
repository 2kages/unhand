package com.twokages.unhand.ui

import android.view.HapticFeedbackConstants
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.twokages.unhand.Connector
import com.twokages.unhand.Line
import com.twokages.unhand.R
import kotlin.time.Duration.Companion.seconds
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.withTimeoutOrNull

/** One try: the app does what an AI does. It calls its own address, and has a button on this page pressed. */
class Trial {
    var round by mutableIntStateOf(0)
    var isRunning by mutableStateOf(true)
    var isPressed by mutableStateOf(false)

    /** Why each part does not work; null: it does. */
    var access by mutableStateOf<String?>(null)
    var relay by mutableStateOf<String?>(null)
    var press by mutableStateOf<String?>(null)

    /** The parts in the order in which a command passes them, each with why it does not work. */
    val legs get() = listOf(R.string.test_leg_access to access, R.string.test_leg_relay to relay, R.string.test_leg_press to press)

    /** What came out of it. */
    val title get() = if (isRunning) R.string.test_running else if (hasPassed) R.string.test_passed else R.string.test_failed
    val hasPassed get() = !isRunning && legs.all { it.second == null }
}

@Composable
fun rememberTrial(connector: Connector): Trial {
    val trial = remember { Trial() }
    val view = LocalView.current
    val target = stringResource(R.string.test_target)
    val off = stringResource(R.string.control_access)
    val connecting = stringResource(R.string.mcp_connecting)
    val blocked = stringResource(R.string.test_blocked)
    val missed = stringResource(R.string.test_missed)
    LaunchedEffect(trial.round) {
        trial.isRunning = true
        trial.isPressed = false
        connector.line.moved()
        delay(1000) // for the page to come to rest
        withTimeoutOrNull(10.seconds) { connector.line.status.first { it == Line.Status.Ready } }
        val why = connector.press(target)
        trial.access = off.takeIf { connector.service.value == null }
        trial.relay = when (val status = connector.line.status.value) {
            Line.Status.Ready -> null
            is Line.Status.Lost -> status.why
            else -> connecting
        }
        trial.press = when {
            why == null -> missed.takeIf { !trial.isPressed }
            trial.access != null || trial.relay != null -> blocked // it says nothing new then
            else -> why
        }
        trial.isRunning = false
        view.performHapticFeedback(if (trial.hasPassed) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.REJECT)
    }
    return trial
}

/** The button that the test presses. It is a real one: the test finds it by reading the screen. [isBig]: as the drawing of a setup page. */
@Composable
fun Target(trial: Trial, isBig: Boolean = false) {
    val (ring, disc, line) = if (isBig) Triple(96.dp, 44.dp, 4.dp) else Triple(64.dp, 28.dp, 3.dp)
    Column(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(22.dp)).clickable(role = Role.Button) { trial.isPressed = true }.padding(horizontal = 16.dp, vertical = if (isBig) 12.dp else 30.dp),
        Arrangement.spacedBy(10.dp), Alignment.CenterHorizontally,
    ) {
        Box(Modifier.size(ring).border(line, if (trial.isPressed) colors.liveFill else colors.outline, CircleShape), Alignment.Center) {
            if (trial.isPressed) Box(Modifier.size(disc).background(colors.liveFill, CircleShape))
        }
        // The words stay until the end: the AI looks for them.
        Text(
            stringResource(if (trial.hasPassed) R.string.test_pressed else R.string.test_target), style = Type.headline,
            color = if (trial.isPressed) colors.live else colors.ink, textAlign = TextAlign.Center,
        )
    }
}

/** What a [Trial] shows on its own page: the button, and each part with what came out of it. */
fun LazyListScope.trial(trial: Trial) {
    item { Card { Target(trial) } }
    item { Footer(stringResource(R.string.test_body)) }
    item {
        Card {
            Column(Modifier.padding(horizontal = 16.dp, vertical = 4.dp)) {
                val legs = trial.legs
                legs.forEachIndexed { i, (name, why) ->
                    fun rail(leg: Int) = if (leg !in 0..<legs.lastIndex) Rail.NONE else if (!trial.isRunning && legs[leg].second == null) Rail.LIVE else Rail.CUT
                    Part({ NodeMark(if (trial.isRunning) Node.BUSY else if (why == null) Node.PASSED else Node.FAIL) }, rail(i - 1), rail(i)) {
                        Text(stringResource(name), style = Type.strong)
                        if (!trial.isRunning && why != null) Text(why, Modifier.padding(top = 2.dp), style = Type.detail, color = colors.ink2)
                    }
                }
            }
        }
    }
}

@Composable
fun TestPage(connector: Connector, back: () -> Unit) {
    val trial = rememberTrial(connector)
    Page(bar = { Bar(stringResource(R.string.test_title), back = back) }) {
        item { Title(stringResource(trial.title)) }
        trial(trial)
        item { BigButton(stringResource(R.string.common_retry), Modifier.fillMaxWidth(), Look.SECONDARY, isEnabled = !trial.isRunning) { trial.round++ } }
    }
}
