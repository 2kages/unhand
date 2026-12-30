package com.twokages.phoneconnector.ui

import android.provider.Settings
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.platform.LocalResources
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.remember
import androidx.compose.runtime.produceState
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.foundation.layout.heightIn
import android.os.Build
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.scale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.twokages.phoneconnector.Ai
import com.twokages.phoneconnector.Call
import com.twokages.phoneconnector.Connector
import com.twokages.phoneconnector.R
import com.twokages.phoneconnector.Stage
import java.util.Locale
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** [isGuide]: the owner looks at it again, and can close it at any time. Where they are is not stored then. */
@Composable
fun Setup(connector: Connector, isUnlimited: Boolean, isGuide: Boolean, leave: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val service by connector.service.collectAsState()
    val account by connector.account.collectAsState()
    var stage by rememberSaveable { mutableStateOf(if (isGuide) Stage.WELCOME else Stage.resume(connector.setup, service != null)) }
    var ai by rememberSaveable { mutableStateOf(connector.ai) }
    // The owner left for a question of Android. Once it is answered with yes, the next page comes without one more tap.
    var isAway by rememberSaveable { mutableStateOf(false) }
    fun show(next: Stage) {
        stage = next
        isAway = false
        if (!isGuide) connector.setup = next
    }
    fun finish() {
        connector.setup = Stage.DONE
        leave()
    }
    val back = { show(Stage.entries[stage.ordinal - 1]) }
    BackHandler(stage > Stage.WELCOME, back)

    /** [isOver]: nothing is left to go back to, or to put off. */
    val bar: @Composable (Boolean) -> Unit = { isOver ->
        Row(Modifier.fillMaxWidth().height(64.dp).padding(horizontal = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            if (stage > Stage.WELCOME && !isOver) RoundButton(R.drawable.ic_arrow_back, stringResource(R.string.common_back), back) else Box(Modifier.size(48.dp))
            val label = stringResource(R.string.common_step, stage.number, Stage.STEPS)
            if (stage.number > 0) StepsMark(stage.number, Stage.STEPS, Modifier.weight(1f).semantics { contentDescription = label }) else Box(Modifier.weight(1f))
            when {
                isGuide -> RoundButton(R.drawable.ic_close, stringResource(R.string.common_close), leave)
                stage.canWait && !isOver -> TextButton(leave) { Text(stringResource(R.string.common_later), style = Type.button, color = colors.ink) }
                else -> Box(Modifier.width(48.dp))
            }
        }
    }
    fun LazyListScope.intro(title: Int, body: Int? = null) = item { Intro(stringResource(title), body?.let { stringResource(it) }, stage.number) }

    key(stage) {
        when (stage) {
            Stage.WELCOME -> Page({
                Row(Modifier.fillMaxWidth().height(64.dp).padding(start = 20.dp, end = 8.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
                    Image(painterResource(R.drawable.wordmark), stringResource(R.string.common_app))
                    if (isGuide) RoundButton(R.drawable.ic_close, stringResource(R.string.common_close), leave)
                }
            }, dock = {
                BigButton(stringResource(R.string.ob_welcome_start), Modifier.fillMaxWidth()) { show(Stage.DOES) }
                Box(Modifier.padding(top = 4.dp)) { Footer(stringResource(R.string.ob_welcome_facts), isCentred = true) }
            }, align = Alignment.Bottom) {
                item { Demo() }
                intro(R.string.ob_welcome_title, R.string.ob_welcome_body)
            }

            Stage.DOES -> Page({ bar(false) }, dock = {
                BigButton(stringResource(R.string.common_continue), Modifier.fillMaxWidth()) { show(Stage.ACCESS) }
            }) {
                intro(R.string.ob_does_title, R.string.ob_does_body)
                item {
                    Card { listOf(R.string.ob_does_ask1, R.string.ob_does_ask2, R.string.ob_does_ask3_android).forEachIndexed { i, it -> Entry(stringResource(it), isFirst = i == 0, isStrong = true) } }
                }
                item { Section(stringResource(R.string.ob_does_control_title)) }
                item {
                    Card {
                        Entry(stringResource(R.string.ob_does_stop), R.drawable.ic_toggle_on, isFirst = true)
                        Entry(stringResource(R.string.ob_does_password), R.drawable.ic_lock)
                        Entry(stringResource(R.string.ob_does_history), R.drawable.ic_history)
                    }
                }
                item { Section(stringResource(R.string.ob_needs_ai_title)) }
                item { Card { Entry(stringResource(R.string.ob_needs_ai), R.drawable.ic_forum, stringResource(R.string.ob_needs_ai_body), isFirst = true, isStrong = true) } }
                item { Footer(stringResource(R.string.ob_does_privacy, HOST)) }
            }

            Stage.ACCESS -> {
                val isOn = service != null
                // Android may refuse the service to an app that came from a file, until the owner allows it elsewhere. The app can't ask
                // Android about it (the app-op is not for apps to read), so it goes by what it sees: back from Settings, and still off.
                var isBlocked by rememberSaveable { mutableStateOf(false) }
                if (isOn && isAway) LaunchedEffect(Unit) { show(Stage.BATTERY) }
                LifecycleResumeEffect(Unit) {
                    val check = if (isAway && Build.VERSION.SDK_INT >= 33) scope.launch {
                        delay(1500) // the service may start a moment after the owner is back
                        isBlocked = connector.service.value == null
                    } else null
                    onPauseOrDispose { check?.cancel() }
                }
                Page({ bar(false) }, dock = {
                    if (isOn) BigButton(stringResource(R.string.common_continue), Modifier.fillMaxWidth()) { show(Stage.BATTERY) }
                    else BigButton(stringResource(R.string.a_access_go), Modifier.fillMaxWidth()) {
                        isAway = true
                        context.openAccessibility(connector)
                    }
                }) {
                    intro(if (isOn) R.string.a_access_on else R.string.a_access_title, R.string.a_access_body)
                    if (!isOn && isBlocked) item {
                        Note(
                            stringResource(R.string.a_restricted_title), stringResource(R.string.a_restricted_body), Tone.WAIT, action = stringResource(R.string.a_restricted_go),
                            onAction = { context.openPage(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, ofApp = true) },
                        ) { Drawn { DrawnRow("⋮", stringResource(R.string.a_restricted_drawn)) } }
                    }
                    item {
                        Card {
                            Column(Modifier.padding(horizontal = 16.dp, vertical = 4.dp)) {
                                Step(1, 3, stringResource(R.string.a_access_s1), isDone = isOn)
                                Step(2, 3, stringResource(R.string.a_access_s2), stringResource(R.string.a_access_s2_body), isDone = isOn)
                                Step(3, 3, stringResource(R.string.a_access_s3), isDone = isOn) {
                                    Drawn { DrawnRow(stringResource(R.string.a_access_drawn), isSwitch = true) }
                                    DrawnAsk(stringResource(R.string.a_access_dialog), listOf(R.string.a_allow, R.string.a_deny, R.string.a_uninstall).map { stringResource(it) }, isStacked = true)
                                    Box(Modifier.height(8.dp))
                                }
                            }
                        }
                    }
                    if (!isOn) item { Footer(stringResource(R.string.a_access_back)) }
                }
            }

            Stage.BATTERY -> {
                if (isUnlimited && isAway) LaunchedEffect(Unit) { show(Stage.TEST) }
                Page({ bar(false) }, dock = {
                    if (isUnlimited) BigButton(stringResource(R.string.common_continue), Modifier.fillMaxWidth()) { show(Stage.TEST) } else {
                        BigButton(stringResource(R.string.a_battery_go), Modifier.fillMaxWidth()) {
                            isAway = true
                            context.askForBackground()
                        }
                        BigButton(stringResource(R.string.a_battery_skip), Modifier.fillMaxWidth(), Look.PLAIN) { show(Stage.TEST) }
                    }
                }) {
                    intro(if (isUnlimited) R.string.a_battery_on else R.string.a_battery_title, R.string.a_battery_body)
                    if (isUnlimited) item { Note(null, stringResource(R.string.settings_allowed), Tone.LIVE, R.drawable.ic_check) } else item {
                        Column {
                            Text(stringResource(R.string.a_battery_next), Modifier.padding(top = 8.dp), style = Type.body, color = colors.ink2)
                            DrawnAsk(stringResource(R.string.a_battery_dialog), listOf(R.string.a_allow, R.string.a_deny).map { stringResource(it) })
                        }
                    }
                    item { Note(null, stringResource(R.string.a_battery_maker)) }
                }
            }

            Stage.TEST -> {
                val trial = rememberTrial(connector)
                Page({ bar(false) }, dock = {
                    if (trial.hasPassed) BigButton(stringResource(R.string.common_continue), Modifier.fillMaxWidth()) { show(Stage.CHOOSE) }
                    else BigButton(stringResource(R.string.common_retry), Modifier.fillMaxWidth(), isBusy = trial.isRunning) { trial.round++ }
                }) {
                    intro(if (trial.isRunning) R.string.ob_test_title else trial.title)
                    trial(trial)
                }
            }

            Stage.CHOOSE -> Page({ bar(false) }) {
                intro(R.string.ob_connect_title, R.string.ob_connect_body)
                choice {
                    ai = it
                    connector.ai = it
                    show(Stage.ADD)
                }
            }

            Stage.ADD -> {
                // A relay that knows of it says when an AI has connected: then there is nothing to confirm.
                LaunchedEffect(Unit) {
                    connector.line.hellos.drop(1).first()
                    show(Stage.TRY)
                }
                Page({ bar(false) }, dock = {
                    BigButton(stringResource(R.string.ob_connect_added), Modifier.fillMaxWidth()) { show(Stage.TRY) }
                }) {
                    item { Intro(ai.adding, step = stage.number) }
                    steps(ai, account)
                }
            }

            else -> {
                val own = stringResource(R.string.common_app)
                // Looked at again, it has to be a request that was made for it.
                val since = rememberSaveable { if (isGuide) System.currentTimeMillis() else 0 }
                val calls by produceState(emptyList<Call>()) {
                    connector.calls.collect { value = withContext(Dispatchers.IO) { connector.history.latest(since, own) } }
                }
                if (calls.isEmpty()) Waiting(ai) { bar(false) } else Page({ bar(true) }, dock = {
                    BigButton(stringResource(R.string.ob_done_home), Modifier.fillMaxWidth(), onClick = ::finish)
                }) {
                    item { Box(Modifier.padding(top = 4.dp).size(52.dp), Alignment.Center) { Box(Modifier.scale(52 / 22f)) { NodeMark(Node.LIVE) } } }
                    item { Intro(stringResource(R.string.ob_try_done), stringResource(R.string.ob_try_done_body, calls.last().client), stage.number) }
                    item {
                        Card {
                            Column(Modifier.padding(horizontal = 16.dp, vertical = 6.dp)) {
                                calls.forEachIndexed { i, call ->
                                    Did(call.describe(LocalResources.current), call.milliseconds / 1000.0, { Dot(colors.liveFill) }, if (i == 0) Rail.NONE else Rail.LIVE, if (i == calls.lastIndex) Rail.NONE else Rail.LIVE)
                                }
                            }
                        }
                    }
                    item {
                        Card {
                            Entry(stringResource(R.string.ob_done_keep_android), R.drawable.ic_apps, isFirst = true, isSmall = true)
                            Entry(stringResource(R.string.ob_done_stop), R.drawable.ic_toggle_on, isSmall = true)
                        }
                    }
                }
            }
        }
    }
}

/** The first request: what to send to [ai], and what to look at while nothing comes. */
@Composable
private fun Waiting(ai: Ai, bar: @Composable () -> Unit) {
    val uri = LocalUriHandler.current
    val prompt = stringResource(R.string.ob_try_prompt)
    val name = ai.label
    Page(bar, dock = {
        if (ai.home == null) CopyButton(stringResource(R.string.ob_try_copy), prompt, Modifier.fillMaxWidth(), icon = null)
        else CopyButton(stringResource(R.string.ob_try_go, name), prompt, Modifier.fillMaxWidth(), icon = null) { uri.openUri(ai.home) }
    }) {
        item {
            Intro(
                if (ai.title == null) stringResource(R.string.ob_try_title_other) else stringResource(R.string.ob_try_title, name),
                if (ai.steps.isEmpty()) stringResource(R.string.ob_try_body_computer, name) else stringResource(R.string.ob_try_body), Stage.TRY.number,
            )
        }
        item { Card { Text(prompt, Modifier.padding(horizontal = 16.dp, vertical = 18.dp), style = Type.strong) } }
        item {
            Row(Modifier.padding(start = 6.dp, top = 4.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                NodeMark(Node.BUSY)
                Text(stringResource(R.string.ob_try_waiting), style = Type.body)
            }
        }
        item { Section(stringResource(R.string.ob_try_help)) }
        item {
            Card {
                Entry(stringResource(ai.help, name), if (ai.steps.isEmpty()) R.drawable.ic_code else R.drawable.ic_forum, isFirst = true, isSmall = true)
                Entry(stringResource(R.string.ob_try_help_android), R.drawable.ic_lock, isSmall = true)
                Entry(stringResource(R.string.ob_try_help_again), R.drawable.ic_sync, isSmall = true)
            }
        }
    }
}

/** [step]: which of the numbered steps the page belongs to. TalkBack reads that at the line of steps above. */
@Composable
private fun Intro(title: String, body: String? = null, step: Int = 0) = Column(Modifier.padding(top = 8.dp, bottom = 10.dp)) {
    if (step > 0) Text(stringResource(R.string.common_step, step, Stage.STEPS), Modifier.padding(bottom = 6.dp).clearAndSetSemantics {}, style = Type.detail, color = colors.ink2)
    Text(title, Modifier.semantics { heading() }, style = Type.display)
    if (body != null) Text(body, Modifier.padding(top = 10.dp), style = Type.body, color = colors.ink2)
}

/** What the product does, drawn as the line: what was asked, and the calls that follow. */
@Composable
private fun Demo() = Column(Modifier.padding(start = 6.dp, end = 6.dp, top = 30.dp)) {
    val ask = stringResource(R.string.ob_does_ask1).trim('“', '”')
    Text(ask, Modifier.background(colors.raised, RoundedCornerShape(20.dp, 20.dp, 20.dp, 6.dp)).padding(horizontal = 16.dp, vertical = 11.dp), style = Type.body)
    val calls = listOf(
        stringResource(R.string.did_open, stringResource(R.string.ob_demo_app)) to 2.0,
        stringResource(R.string.did_tapOn, stringResource(R.string.ob_demo_search)) to 1.8,
        stringResource(R.string.did_type, stringResource(R.string.ob_demo_typed)) to 5.8,
        stringResource(R.string.did_scroll) to 1.5,
        stringResource(R.string.did_tapOn, stringResource(R.string.ob_demo_filter)) to 1.8,
    )
    calls.forEachIndexed { i, (did, seconds) ->
        val isLast = i == calls.lastIndex
        Did(did, seconds, { if (isLast) NodeMark(Node.LIVE) else Dot(colors.liveFill) }, Rail.LIVE, if (isLast) Rail.NONE else Rail.LIVE)
    }
}

/** Something that was done on the phone, and how long it took. */
@Composable
private fun Did(what: String, seconds: Double, node: @Composable () -> Unit, top: Rail, bottom: Rail) = Part(node, top, bottom) {
    Row(Modifier.heightIn(min = 24.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        Text(what, Modifier.weight(1f), style = Type.body)
        Text(stringResource(R.string.call_seconds, String.format(Locale.getDefault(), "%.1f", seconds)), style = Type.stamp, color = colors.ink3)
    }
}
