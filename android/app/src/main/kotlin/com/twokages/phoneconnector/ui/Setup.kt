package com.twokages.phoneconnector.ui

import android.provider.Settings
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
import com.twokages.phoneconnector.Connector
import com.twokages.phoneconnector.R

// The pages of the setup, in their order. The numbered steps are those from ACCESS to TEST.
private const val WELCOME = 0
private const val DOES = 1
private const val ACCESS = 2
private const val BATTERY = 3
private const val CONNECT = 4
private const val TEST = 5
private const val DONE = 6
const val FIRST_STEP = ACCESS

/** [isGuide]: the owner looks at it again, and can close it at any time. */
@Composable
fun Setup(connector: Connector, isUnlimited: Boolean, isGuide: Boolean, leave: () -> Unit) {
    val service by connector.service.collectAsState()
    var page by rememberSaveable {
        // Facts beat what was stored: without the service there is nothing to go on with.
        val stored = if (isGuide) WELCOME else connector.setup ?: WELCOME
        mutableIntStateOf(if (service == null) stored.coerceAtMost(ACCESS) else stored)
    }
    var guide by rememberSaveable { mutableStateOf(Guide.CHATGPT) }
    fun show(next: Int) {
        page = next
        if (!isGuide && next <= TEST) connector.setup = next
    }
    fun finish() {
        connector.setup = null
        leave()
    }
    val back: (() -> Unit)? = if (page > WELCOME) ({ show(page - 1) }) else null
    BackHandler(page in DOES..TEST) { back?.invoke() }

    val bar: @Composable () -> Unit = {
        Row(Modifier.fillMaxWidth().height(64.dp).padding(horizontal = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            if (back != null && page < DONE) RoundButton(R.drawable.ic_arrow_back, stringResource(R.string.common_back), back) else Box(Modifier.size(48.dp))
            val (step, total) = page - FIRST_STEP + 1 to TEST - FIRST_STEP + 1
            val label = stringResource(R.string.common_step, step, total)
            if (step in 1..total) StepsMark(step, total, Modifier.weight(1f).semantics { contentDescription = label }) else Box(Modifier.weight(1f))
            when {
                isGuide -> RoundButton(R.drawable.ic_close, stringResource(R.string.common_close), leave)
                page == CONNECT || page == TEST -> TextButton(leave) { Text(stringResource(R.string.common_later), style = Type.button, color = colors.ink) }
                else -> Box(Modifier.width(48.dp))
            }
        }
    }

    key(page) {
        val context = LocalContext.current
        when (page) {
            WELCOME -> Page({
                Row(Modifier.fillMaxWidth().height(64.dp).padding(start = 20.dp, end = 8.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
                    Image(painterResource(R.drawable.wordmark), stringResource(R.string.common_app))
                    if (isGuide) RoundButton(R.drawable.ic_close, stringResource(R.string.common_close), leave)
                }
            }, dock = {
                BigButton(stringResource(R.string.ob_welcome_start), Modifier.fillMaxWidth()) { show(DOES) }
                Box(Modifier.padding(top = 4.dp)) { Footer(stringResource(R.string.ob_welcome_facts), isCentred = true) }
            }, align = Alignment.Bottom) {
                item { Demo() }
                intro(R.string.ob_welcome_title, R.string.ob_welcome_body)
            }

            DOES -> Page(bar, dock = {
                BigButton(stringResource(R.string.common_continue), Modifier.fillMaxWidth()) { show(ACCESS) }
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
                item { Footer(stringResource(R.string.ob_does_privacy, HOST)) }
            }

            ACCESS -> Page(bar, dock = {
                if (service != null) BigButton(stringResource(R.string.common_continue), Modifier.fillMaxWidth()) { show(BATTERY) }
                else BigButton(stringResource(R.string.a_access_go), Modifier.fillMaxWidth()) { context.openAccessibility() }
            }) {
                intro(if (service != null) R.string.a_access_on else R.string.a_access_title, R.string.a_access_body)
                item {
                    Card {
                        Column(Modifier.padding(horizontal = 16.dp, vertical = 4.dp)) {
                            val isOn = service != null
                            Step(1, isOn, stringResource(R.string.a_access_s1))
                            Step(2, isOn, stringResource(R.string.a_access_s2), stringResource(R.string.a_access_s2_body))
                            Step(3, isOn, stringResource(R.string.a_access_s3), isLast = true) { DrawnSwitch(stringResource(R.string.a_access_drawn)) }
                        }
                    }
                }
                if (service == null) item {
                    Note(stringResource(R.string.a_restricted_title), stringResource(R.string.a_restricted_body), Tone.WAIT, action = stringResource(R.string.a_restricted_go)) {
                        context.openPage(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, ofApp = true)
                    }
                }
            }

            BATTERY -> Page(bar, dock = {
                if (isUnlimited) BigButton(stringResource(R.string.common_continue), Modifier.fillMaxWidth()) { show(CONNECT) } else {
                    BigButton(stringResource(R.string.a_battery_go), Modifier.fillMaxWidth()) { context.askForBackground() }
                    BigButton(stringResource(R.string.a_battery_skip), Modifier.fillMaxWidth(), Look.PLAIN) { show(CONNECT) }
                }
            }) {
                intro(if (isUnlimited) R.string.a_battery_on else R.string.a_battery_title, R.string.a_battery_body)
                if (isUnlimited) item { Note(null, stringResource(R.string.settings_allowed), Tone.LIVE, R.drawable.ic_check) }
                item { Note(null, stringResource(R.string.a_battery_maker)) }
            }

            CONNECT -> Page(bar, dock = {
                BigButton(stringResource(R.string.ob_connect_added), Modifier.fillMaxWidth()) { show(TEST) }
            }) {
                intro(R.string.ob_connect_title, R.string.ob_connect_body)
                item {
                    val account by connector.account.collectAsState()
                    AddressCard(account)
                }
                item { Note(null, stringResource(R.string.ob_connect_computer), icon = R.drawable.ic_devices) }
                guide(guide) { guide = it }
            }

            TEST -> {
                val trial = rememberTrial(connector)
                Page(bar, dock = {
                    if (trial.hasPassed) BigButton(stringResource(R.string.common_continue), Modifier.fillMaxWidth()) { show(DONE) }
                    else BigButton(stringResource(R.string.common_retry), Modifier.fillMaxWidth(), isBusy = trial.isRunning) { trial.round++ }
                }) {
                    item { Intro(stringResource(if (trial.isRunning) R.string.ob_test_title else trial.title)) }
                    trial(trial)
                }
            }

            else -> {
                val uri = LocalUriHandler.current
                Page(bar, dock = {
                    BigButton(stringResource(R.string.ob_done_open, guide.ai), Modifier.fillMaxWidth()) {
                        finish()
                        uri.openUri(guide.home)
                    }
                    BigButton(stringResource(R.string.ob_done_home), Modifier.fillMaxWidth(), Look.PLAIN, onClick = ::finish)
                }) {
                    item { Box(Modifier.padding(top = 120.dp, bottom = 24.dp).size(72.dp), Alignment.Center) { Box(Modifier.scale(3f)) { NodeMark(Node.LIVE) } } }
                    item { Intro(stringResource(R.string.ob_done_title), stringResource(R.string.ob_done_body, guide.ai)) }
                    item {
                        val prompt = stringResource(R.string.ob_done_prompt)
                        Card {
                            Column(Modifier.padding(horizontal = 16.dp, vertical = 18.dp)) {
                                Text(prompt, style = Type.strong)
                                CopyButton(R.string.common_copy, prompt, Modifier.padding(top = 10.dp))
                            }
                        }
                    }
                    item { Note(null, stringResource(R.string.ob_done_note_android)) }
                }
            }
        }
    }
}

private fun LazyListScope.intro(title: Int, body: Int) = item { Intro(stringResource(title), stringResource(body)) }

@Composable
private fun Intro(title: String, body: String? = null) = Column(Modifier.padding(top = 8.dp, bottom = 10.dp), Arrangement.spacedBy(10.dp)) {
    Text(title, Modifier.semantics { heading() }, style = Type.display)
    if (body != null) Text(body, style = Type.body, color = colors.ink2)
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
        Part({ if (isLast) NodeMark(Node.LIVE) else Dot(colors.liveFill) }, Rail.LIVE, if (isLast) Rail.NONE else Rail.LIVE) {
            Row(Modifier.height(24.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(did, Modifier.weight(1f), style = Type.body)
                Text(stringResource(R.string.call_seconds, "%.1f".format(seconds)), style = Type.stamp, color = colors.ink3)
            }
        }
    }
}

@Composable
private fun Step(number: Int, isDone: Boolean, title: String, detail: String? = null, isLast: Boolean = false, content: @Composable () -> Unit = {}) {
    val rail = if (isDone) Rail.LIVE else Rail.PLAIN
    val node = if (isDone) Node.PASSED else if (number == 1) Node.CURRENT else Node.NEXT
    Part({ NodeMark(node, number) }, if (number == 1) Rail.NONE else rail, if (isLast) Rail.NONE else rail) {
        Text(title, style = Type.headline)
        if (detail != null) Text(detail, Modifier.padding(top = 2.dp), style = Type.detail, color = colors.ink2)
        content()
    }
}

/** What the owner has to find in Android's settings. */
@Composable
private fun DrawnSwitch(name: String) = Box(Modifier.padding(top = 10.dp, bottom = 6.dp).background(colors.raised, RoundedCornerShape(14.dp)).padding(10.dp)) {
    Row(
        Modifier.fillMaxWidth().background(colors.surface, RoundedCornerShape(12.dp)).padding(horizontal = 12.dp, vertical = 7.dp),
        Arrangement.SpaceBetween, Alignment.CenterVertically,
    ) {
        Text(name, style = Type.detail)
        Box(Modifier.size(42.dp, 26.dp).background(colors.liveFill, CircleShape).padding(3.dp), Alignment.CenterEnd) { Box(Modifier.size(20.dp).background(colors.onLive, CircleShape)) }
    }
}
