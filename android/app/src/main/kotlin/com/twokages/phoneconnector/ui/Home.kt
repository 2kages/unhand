package com.twokages.phoneconnector.ui

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.PersistableBundle
import android.view.HapticFeedbackConstants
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
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.twokages.phoneconnector.Account
import com.twokages.phoneconnector.Connector
import com.twokages.phoneconnector.Conversation
import com.twokages.phoneconnector.Line
import com.twokages.phoneconnector.R
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

@Composable
fun Home(connector: Connector, isUnlimited: Boolean, go: (Route) -> Unit) {
    val isAllowed by connector.isAllowed.collectAsState()
    val isOpen by connector.isOpen.collectAsState()
    val isOnline by connector.isOnline.collectAsState()
    val service by connector.service.collectAsState()
    val relay by connector.line.status.collectAsState()
    val work by connector.line.work.collectAsState()
    val calls by connector.calls.collectAsState()
    var conversations by remember { mutableStateOf<List<Conversation>?>(null) }
    LaunchedEffect(calls) { conversations = withContext(Dispatchers.IO) { connector.history.all() } }

    val isReady = isAllowed && service != null
    val isLive = isReady && isOpen && relay == Line.Status.Ready
    Page(bar = {
        Row(Modifier.fillMaxWidth().height(64.dp).padding(start = 20.dp, end = 8.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
            Image(painterResource(R.drawable.wordmark), stringResource(R.string.common_app))
            RoundButton(R.drawable.ic_settings, stringResource(R.string.home_settings), { go(Route.Settings) })
        }
    }) {
        item {
            val client = work?.takeIf { it.ended == 0L }?.client
            Title(
                when {
                    client != null -> stringResource(R.string.home_live_ai, client)
                    !isAllowed -> stringResource(R.string.home_paused)
                    service == null -> stringResource(R.string.home_action)
                    !isOpen -> stringResource(R.string.home_closed)
                    !isOnline -> stringResource(R.string.home_offline)
                    !isLive -> stringResource(R.string.home_relay)
                    else -> stringResource(R.string.home_live_android)
                },
            )
        }
        connector.setup?.let { step ->
            item {
                Card {
                    val name = listOf(R.string.a_access_title, R.string.a_battery_title, R.string.ob_connect_title, R.string.ob_test_title)[(step - FIRST_STEP).coerceIn(0, 3)]
                    Entry(stringResource(R.string.home_finish), R.drawable.ic_checklist, stringResource(R.string.home_finish_body, stringResource(name)), isFirst = true, isStrong = true) { go(Route.Setup) }
                }
            }
        }
        item {
            Card {
                val address by connector.account.collectAsState()
                val context = LocalContext.current
                Column(Modifier.padding(horizontal = 16.dp, vertical = 4.dp)) {
                    fun rail(isSolid: Boolean) = if (isSolid) Rail.LIVE else Rail.CUT
                    End(R.drawable.ic_smartphone, stringResource(R.string.home_node_phone_android), top = Rail.NONE, bottom = rail(isReady))

                    val control = when {
                        !isAllowed -> Node.OFF
                        service == null -> Node.WAIT
                        else -> Node.LIVE
                    }
                    Part({ NodeMark(control) }, rail(isReady), rail(isLive)) {
                        Head(stringResource(R.string.home_control), isAllowed, connector::allow)
                        when (control) {
                            Node.OFF -> State(control, stringResource(R.string.control_off), stringResource(R.string.control_off_body))
                            Node.WAIT -> State(control, stringResource(R.string.control_access), stringResource(R.string.control_access_body), stringResource(R.string.a_access_go)) { context.openAccessibility() }
                            else -> {
                                State(control, stringResource(R.string.control_ready), stringResource(R.string.control_ready_body_android))
                                if (!isUnlimited) Box(Modifier.padding(top = 10.dp)) {
                                    Note(null, stringResource(R.string.control_battery), Tone.WAIT, R.drawable.ic_battery_charging_full, stringResource(R.string.a_battery_go)) { context.askForBackground() }
                                }
                            }
                        }
                    }

                    val mcp = when {
                        !isOpen || !isReady -> Node.OFF
                        isLive -> Node.LIVE
                        else -> Node.BUSY
                    }
                    Part({ NodeMark(mcp, calls = calls) }, rail(isLive), rail(isLive)) {
                        Head(stringResource(R.string.home_mcp), isOpen, connector::open)
                        when {
                            !isOpen -> State(mcp, stringResource(R.string.mcp_off), stringResource(R.string.mcp_off_body))
                            !isReady -> State(mcp, stringResource(R.string.mcp_waitControl))
                            isLive -> State(mcp, stringResource(R.string.mcp_on), stringResource(R.string.mcp_on_body))
                            !isOnline -> State(mcp, stringResource(R.string.mcp_waitNetwork))
                            else -> State(mcp, stringResource(R.string.mcp_connecting), (relay as? Line.Status.Lost)?.why)
                        }
                    }

                    End(R.drawable.ic_forum, stringResource(R.string.home_node_ai), top = rail(isLive), bottom = Rail.NONE) { Address(address) }
                }
            }
        }
        item {
            Card { Entry(stringResource(R.string.home_talk), R.drawable.ic_graphic_eq, stringResource(R.string.home_talk_body), isFirst = true, isStrong = true, end = R.drawable.ic_arrow_outward) { connector.talk() } }
        }
        item {
            Card {
                Entry(stringResource(R.string.home_guide), R.drawable.ic_add_circle, isFirst = true) { go(Route.Guide) }
                Entry(stringResource(R.string.home_test), R.drawable.ic_touch_app, isEnabled = isAllowed && isOpen) { go(Route.Test) }
            }
        }
        latest(conversations, go) { id ->
            connector.history.delete(id)
            conversations = conversations?.filter { it.id != id }
        }
    }
}

/** One end of the line. */
@Composable
private fun End(icon: Int, name: String, top: Rail, bottom: Rail, content: @Composable () -> Unit = {}) =
    Part({ Icon(painterResource(icon), null, Modifier.size(24.dp).padding(2.dp), colors.ink) }, top, bottom) {
        Text(name, style = Type.detail.copy(fontWeight = Type.strong.fontWeight, lineHeight = Type.headline.lineHeight), color = colors.ink2)
        content()
    }

/** A switch and its name: all of it can be touched. */
@Composable
private fun Head(name: String, isOn: Boolean, set: (Boolean) -> Unit) {
    val view = LocalView.current
    Row(
        Modifier.fillMaxWidth().toggleable(isOn, role = Role.Switch) {
            if (Build.VERSION.SDK_INT >= 34) view.performHapticFeedback(if (it) HapticFeedbackConstants.TOGGLE_ON else HapticFeedbackConstants.TOGGLE_OFF)
            set(it)
        },
        Arrangement.spacedBy(12.dp), Alignment.CenterVertically,
    ) {
        Text(name, Modifier.weight(1f), style = Type.headline)
        Switch(
            isOn, null, Modifier.height(32.dp),
            colors = SwitchDefaults.colors(
                checkedThumbColor = colors.onLive, checkedTrackColor = colors.liveFill,
                uncheckedThumbColor = colors.outline, uncheckedTrackColor = colors.raised, uncheckedBorderColor = colors.outline,
            ),
        )
    }
}

@Composable
fun AddressCard(account: Account) = Card { Column(Modifier.padding(start = 16.dp, end = 16.dp, top = 10.dp, bottom = 8.dp)) { Address(account) } }

/** The address, which is a key: it says so, always. */
@Composable
fun Address(account: Account) {
    val context = LocalContext.current
    Text(
        account.address.removePrefix("https://"), Modifier.padding(top = 8.dp).fillMaxWidth().background(colors.raised, RoundedCornerShape(14.dp)).padding(horizontal = 14.dp, vertical = 11.dp),
        style = Type.code, maxLines = 1, overflow = TextOverflow.MiddleEllipsis, softWrap = false,
    )
    Row(Modifier.padding(top = 8.dp), Arrangement.spacedBy(8.dp)) {
        CopyButton(R.string.home_address_copy, account.address, Modifier.weight(1f), isSecret = true)
        RoundButton(R.drawable.ic_share, stringResource(R.string.home_address_share), { context.shareText(account.address) }, fill = colors.raised, size = 40.dp)
    }
    Text(stringResource(R.string.home_address_warn), Modifier.padding(top = 10.dp, bottom = 10.dp), style = Type.detail, color = colors.ink3)
}

@Composable
fun CopyButton(label: Int, text: String, modifier: Modifier = Modifier, isSecret: Boolean = false) {
    val context = LocalContext.current
    val view = LocalView.current
    var copies by remember { mutableIntStateOf(0) }
    var isCopied by remember { mutableStateOf(false) }
    LaunchedEffect(copies) {
        if (copies == 0) return@LaunchedEffect
        isCopied = true
        delay(3000)
        isCopied = false
    }
    BigButton(
        stringResource(if (isCopied) R.string.common_copied else label), modifier, Look.SECONDARY, isSmall = true,
        icon = if (isCopied) R.drawable.ic_check else R.drawable.ic_content_copy,
    ) {
        val clip = ClipData.newPlainText("", text)
        // Android shows what was copied, unless it is told not to.
        if (isSecret) clip.description.extras = PersistableBundle().apply { putBoolean(SENSITIVE, true) }
        context.getSystemService(ClipboardManager::class.java).setPrimaryClip(clip)
        view.performHapticFeedback(HapticFeedbackConstants.CONFIRM)
        copies++
    }
}

/** `ClipDescription.EXTRA_IS_SENSITIVE`, which only Android 13 has a name for. */
private const val SENSITIVE = "android.content.extra.IS_SENSITIVE"

private fun Context.shareText(text: String) =
    startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text), null))
