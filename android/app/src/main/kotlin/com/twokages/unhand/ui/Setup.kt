package com.twokages.unhand.ui

import android.content.Context
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.os.Build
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
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.LifecycleResumeEffect
import com.twokages.unhand.Ai
import com.twokages.unhand.Call
import com.twokages.unhand.Connector
import com.twokages.unhand.R
import com.twokages.unhand.Stage
import java.util.Locale
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** The pages of step 1. Android may refuse the service to an app that came as a file, once: then it has to be allowed elsewhere first. */
private enum class Access { FIRST, BLOCKED, SWITCH }

/** [isGuide]: the owner looks at it again, and can close it at any time. Where they are is not stored then. */
@Composable
fun Setup(connector: Connector, isUnlimited: Boolean, isGuide: Boolean, go: (Route) -> Unit, leave: () -> Unit) {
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
    // Android's back gesture works on every page, also where no arrow is drawn.
    val back = { show(Stage.entries[stage.ordinal - 1]) }
    BackHandler(stage > Stage.WELCOME, back)

    /** [isOver]: nothing is left to go back to, or to put off. */
    val bar: @Composable (Boolean) -> Unit = { isOver ->
        Row(Modifier.fillMaxWidth().height(64.dp).padding(horizontal = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            if (stage != Stage.TEST && !isOver) RoundButton(R.drawable.ic_arrow_back, stringResource(R.string.common_back), back) else Box(Modifier.size(48.dp))
            val step = if (isOver) Stage.STEPS + 1 else stage.number
            val label = stringResource(R.string.common_step, stage.number, Stage.STEPS)
            StepsMark(step, Stage.STEPS, Modifier.weight(1f).semantics { contentDescription = label })
            when {
                isGuide -> RoundButton(R.drawable.ic_close, stringResource(R.string.common_close), leave)
                stage.canWait && !isOver -> TextButton(leave) { Text(stringResource(R.string.common_later), style = Type.button, color = colors.ink) }
                else -> Box(Modifier.width(48.dp))
            }
        }
    }
    val wide = Modifier.fillMaxWidth()

    key(stage) {
        when (stage) {
            Stage.WELCOME -> SetupPage({
                Row(Modifier.fillMaxWidth().height(64.dp).padding(start = 20.dp, end = 8.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
                    Image(painterResource(R.drawable.wordmark), stringResource(R.string.common_app))
                    if (isGuide) RoundButton(R.drawable.ic_close, stringResource(R.string.common_close), leave)
                }
            }, stringResource(R.string.ob_welcome_title), stringResource(R.string.ob_welcome_body_android), dock = {
                BigButton(stringResource(R.string.ob_welcome_start), wide) { show(Stage.ACCESS) }
                BigButton(stringResource(R.string.ob_welcome_which), wide, Look.PLAIN) { go(Route.Guide) }
            }) { Pieces(listOf(Piece { Demo() }), it) }

            Stage.ACCESS -> {
                val isOn = service != null
                // The app can't ask Android whether it is restricted. It goes by how it was installed, and by what it sees:
                // back from Settings, and the service still off.
                var page by rememberSaveable { mutableStateOf(if (!isOn && connector.setup <= Stage.ACCESS && context.cameAsFile()) Access.FIRST else Access.SWITCH) }
                if (isOn && isAway) LaunchedEffect(Unit) { show(Stage.BATTERY) }
                LifecycleResumeEffect(Unit) {
                    val check = if (isAway && Build.VERSION.SDK_INT >= 33) scope.launch {
                        delay(1500) // the service may start a moment after the owner is back
                        if (connector.service.value == null) page = Access.BLOCKED
                    } else null
                    onPauseOrDispose { check?.cancel() }
                }
                val toAccessibility = @Composable {
                    BigButton(stringResource(R.string.a_access_go), wide) {
                        isAway = true
                        context.openAccessibility(connector)
                    }
                }
                // No picture yet on the pages of step 1 and 2: they will show Android's own screens as they are.
                when {
                    isOn || page == Access.SWITCH -> SetupPage(
                        { bar(false) }, stringResource(if (isOn) R.string.a_access_on else R.string.a_access_title), if (isOn) null else stringResource(R.string.a_access_body),
                        dock = { if (isOn) BigButton(stringResource(R.string.common_continue), wide) { show(Stage.BATTERY) } else toAccessibility() }, art = null,
                    )
                    page == Access.FIRST -> SetupPage(
                        { bar(false) }, stringResource(R.string.a_restricted_first_title), stringResource(R.string.a_restricted_first), dock = { toAccessibility() }, art = null,
                    )
                    else -> SetupPage({ bar(false) }, stringResource(R.string.a_restricted_title), stringResource(R.string.a_restricted_body), dock = {
                        // The app can't know whether the owner allowed it there: back from App info, the page with the switch comes.
                        BigButton(stringResource(R.string.a_restricted_go), wide) {
                            isAway = false
                            page = Access.SWITCH
                            context.openPage(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, ofApp = true)
                        }
                        BigButton(stringResource(R.string.a_restricted_not), wide, Look.PLAIN) {
                            isAway = false
                            page = Access.SWITCH
                        }
                    }, art = null)
                }
            }

            Stage.BATTERY -> {
                if (isUnlimited && isAway) LaunchedEffect(Unit) { show(Stage.TEST) }
                SetupPage(
                    { bar(false) }, stringResource(if (isUnlimited) R.string.a_battery_on else R.string.a_battery_title), if (isUnlimited) null else stringResource(R.string.a_battery_body),
                    dock = {
                        if (isUnlimited) BigButton(stringResource(R.string.common_continue), wide) { show(Stage.TEST) } else {
                            BigButton(stringResource(R.string.a_battery_go), wide) {
                                isAway = true
                                context.askForBackground()
                            }
                            BigButton(stringResource(R.string.a_battery_skip), wide, Look.PLAIN) { show(Stage.TEST) }
                        }
                    }, art = null,
                )
            }

            // The owner taps nothing here: the app does what an AI will do.
            Stage.TEST -> {
                val trial = rememberTrial(connector)
                val broken = if (trial.isRunning) null else trial.legs.firstOrNull { it.second != null }
                SetupPage(
                    { bar(false) },
                    stringResource(if (trial.isRunning) R.string.ob_start_title else if (broken == null) R.string.ob_start_ready_android else R.string.test_failed),
                    if (trial.hasPassed) stringResource(R.string.ob_start_ready_body) else null,
                    top = broken?.let { (leg, why) -> { Note(stringResource(leg), why, Tone.FAIL) } },
                    extra = if (trial.isRunning) ({ Waiting(stringResource(R.string.ob_start_test)) }) else null,
                    dock = when {
                        trial.isRunning -> null
                        broken == null -> ({ BigButton(stringResource(R.string.common_continue), wide) { show(Stage.CHOOSE) } })
                        else -> ({ BigButton(stringResource(R.string.common_retry), wide) { trial.round++ } })
                    },
                    isReal = true,
                ) { Zoom(it) { Target(trial, isBig = true) } }
            }

            Stage.CHOOSE -> Page({ bar(false) }) {
                item { Text(stringResource(R.string.ob_connect_title), Modifier.padding(start = 4.dp, top = 8.dp, bottom = 10.dp).semantics { heading() }, style = Type.display) }
                choice(go) {
                    ai = it
                    connector.ai = it
                    show(Stage.ADD)
                }
            }

            Stage.ADD -> {
                // A relay that knows of it says when an AI has connected. It can be missed, so the owner can say it too.
                LaunchedEffect(Unit) {
                    connector.line.hellos.drop(1).first()
                    show(Stage.TRY)
                }
                Adding(ai, account, { bar(false) }) { show(Stage.TRY) }
            }

            else -> {
                val own = stringResource(R.string.common_app)
                // Looked at again, it has to be a request that was made for it.
                val since = rememberSaveable { if (isGuide) System.currentTimeMillis() else 0 }
                val calls by produceState(emptyList<Call>()) {
                    connector.calls.collect { value = withContext(Dispatchers.IO) { connector.history.latest(since, own) } }
                }
                if (calls.isEmpty()) First(ai) { bar(false) } else {
                    BackHandler(onBack = ::finish) // nothing is left to go back to
                    SetupPage({ bar(true) }, stringResource(R.string.ob_try_done), stringResource(R.string.ob_done_keep_android), dock = {
                        BigButton(stringResource(R.string.ob_done_home), wide, onClick = ::finish)
                    }) {
                        Zoom(it) {
                            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                                Row(Modifier.padding(horizontal = 4.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
                                    NodeMark(Node.LIVE)
                                    Text(calls.last().client, style = Type.headline)
                                }
                                Column(Modifier.fillMaxWidth().background(colors.surface, RoundedCornerShape(16.dp)).padding(start = 14.dp, end = 14.dp, top = 2.dp, bottom = 6.dp)) {
                                    calls.forEachIndexed { i, call ->
                                        Did(call.describe(LocalResources.current), call.milliseconds / 1000.0, { Dot(colors.liveFill) }, if (i == 0) Rail.NONE else Rail.LIVE, if (i == calls.lastIndex) Rail.NONE else Rail.LIVE)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

/** The first request: the sentence to send to [ai]. The page waits until an AI has really called. */
@Composable
private fun First(ai: Ai, bar: @Composable () -> Unit) {
    val uri = LocalUriHandler.current
    val prompt = stringResource(R.string.ob_try_prompt)
    val name = ai.label
    SetupPage(
        bar, if (ai.title == null) stringResource(R.string.ob_try_title_other) else stringResource(R.string.ob_try_title, name),
        stringResource(if (ai.isCommand) R.string.ob_try_body_computer else R.string.ob_try_body),
        extra = { More(stringResource(R.string.ob_try_help), stringResource(ai.help, name) + " " + stringResource(R.string.ob_try_help_unlocked)) },
        dock = {
            if (ai.home == null) CopyButton(stringResource(R.string.ob_try_copy), prompt, Modifier.fillMaxWidth(), icon = null)
            else CopyButton(stringResource(R.string.ob_try_go, name), prompt, Modifier.fillMaxWidth(), icon = null) { uri.openUri(ai.home) }
        },
    ) {
        Zoom(it) {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Asked(prompt)
                Waiting(if (ai.title == null) stringResource(R.string.ob_try_waiting_other) else stringResource(R.string.ob_try_waiting, name))
            }
        }
    }
}

/** What the product does: what was asked, and the calls that follow. */
@Composable
private fun Demo() = Column {
    Asked(stringResource(R.string.ob_demo_ask))
    val calls = listOf(
        stringResource(R.string.did_open, stringResource(R.string.ob_demo_app)) to 2.0,
        stringResource(R.string.did_tapOn, stringResource(R.string.ob_demo_search)) to 1.8,
        stringResource(R.string.did_type, stringResource(R.string.ob_demo_typed)) to 5.8,
        stringResource(R.string.did_scroll) to 1.5,
        stringResource(R.string.did_tapOn, stringResource(R.string.ob_demo_filter)) to 1.8,
    )
    Column(Modifier.padding(horizontal = 6.dp)) {
        calls.forEachIndexed { i, (did, seconds) ->
            val isLast = i == calls.lastIndex
            Did(did, seconds, { if (isLast) NodeMark(Node.LIVE) else Dot(colors.liveFill) }, Rail.LIVE, if (isLast) Rail.NONE else Rail.LIVE)
        }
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

/**
 * Android says that the app was installed from a file (Android 13 or later). Such an app may be refused the service at
 * the first try. It is a hint, not proof: not every phone refuses.
 */
private fun Context.cameAsFile(): Boolean {
    if (Build.VERSION.SDK_INT < 33) return false
    val source = try {
        packageManager.getInstallSourceInfo(packageName).packageSource
    } catch (_: PackageManager.NameNotFoundException) {
        return false
    }
    return source == PackageInstaller.PACKAGE_SOURCE_LOCAL_FILE || source == PackageInstaller.PACKAGE_SOURCE_DOWNLOADED_FILE
}
