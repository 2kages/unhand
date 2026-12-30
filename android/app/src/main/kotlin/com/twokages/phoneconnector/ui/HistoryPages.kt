package com.twokages.phoneconnector.ui

import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.text.format.DateUtils
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.clickable
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.SwipeToDismissBox
import androidx.compose.material3.SwipeToDismissBoxValue
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberSwipeToDismissBoxState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import com.twokages.phoneconnector.Call
import com.twokages.phoneconnector.Connector
import com.twokages.phoneconnector.Conversation
import com.twokages.phoneconnector.R
import java.io.File
import java.text.DateFormat
import java.util.Date
import java.util.Locale
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

/** The latest conversations, on Home. [conversations]: null before they are read. */
fun LazyListScope.latest(conversations: List<Conversation>?, go: (Route) -> Unit, delete: (String) -> Unit) {
    if (conversations == null) return
    item { Section(stringResource(R.string.home_recent)) }
    if (conversations.isEmpty()) {
        item { Card { Text(stringResource(R.string.home_recent_empty), Modifier.padding(horizontal = 16.dp, vertical = 18.dp), style = Type.body, color = colors.ink2) } }
        return
    }
    item {
        Card {
            conversations.take(5).forEachIndexed { i, it -> key(it.id) { ConversationRow(it, i == 0, { go(Route.Talk(it.id)) }, { delete(it.id) }) } }
            Entry(stringResource(R.string.home_recent_all, conversations.size), icon = null) { go(Route.History) }
        }
    }
}

@Composable
fun HistoryPage(connector: Connector, go: (Route) -> Unit, back: () -> Unit) {
    val calls by connector.calls.collectAsState()
    var conversations by remember { mutableStateOf<List<Conversation>?>(null) }
    var isAsking by remember { mutableStateOf(false) }
    LaunchedEffect(calls) { conversations = withContext(Dispatchers.IO) { connector.history.all() } }
    LaunchedEffect(conversations?.isEmpty()) { if (conversations?.isEmpty() == true) back() }

    Page(bar = {
        Bar(stringResource(R.string.history_title), back = back) {
            TextButton({ isAsking = true }) { Text(stringResource(R.string.history_deleteAll), style = Type.button, color = colors.fail) }
        }
    }) {
        val all = conversations.orEmpty()
        item {
            Card {
                all.forEachIndexed { i, it ->
                    key(it.id) {
                        ConversationRow(it, i == 0, { go(Route.Talk(it.id)) }) {
                            connector.history.delete(it.id)
                            conversations = conversations.orEmpty().filter { other -> other.id != it.id }
                        }
                    }
                }
            }
        }
        item { Footer(stringResource(R.string.history_onPhone)) }
    }
    if (isAsking) Ask(
        stringResource(R.string.history_deleteAll_ask), conversations.orEmpty().size.let { pluralStringResource(R.plurals.history_deleteAll_body, it, it) }, stringResource(R.string.history_deleteAll), { isAsking = false },
    ) {
        isAsking = false
        connector.history.deleteAll()
        conversations = emptyList()
    }
}

/** A swipe to either side deletes it, and so does the menu of a long press. */
@Composable
private fun ConversationRow(conversation: Conversation, isFirst: Boolean, open: () -> Unit, delete: () -> Unit) {
    var hasMenu by remember { mutableStateOf(false) }
    val state = rememberSwipeToDismissBoxState()
    LaunchedEffect(state.currentValue) { if (state.currentValue != SwipeToDismissBoxValue.Settled) delete() }
    SwipeToDismissBox(state, {
        val atStart = state.dismissDirection == SwipeToDismissBoxValue.StartToEnd
        Box(Modifier.fillMaxSize().background(colors.failFill).padding(horizontal = 20.dp), if (atStart) Alignment.CenterStart else Alignment.CenterEnd) {
            Icon(painterResource(R.drawable.ic_delete), stringResource(R.string.common_delete), Modifier.size(20.dp), colors.onFail)
        }
    }) {
        Column(Modifier.fillMaxWidth().background(colors.surface)) {
            if (!isFirst) Box(Modifier.padding(start = 16.dp).fillMaxWidth().size(1.dp).background(colors.hairline))
            Row(
                Modifier.fillMaxWidth().combinedClickable(onLongClick = { hasMenu = true }, onClick = open).defaultMinSize(minHeight = 54.dp).padding(horizontal = 16.dp, vertical = 13.dp),
                Arrangement.spacedBy(14.dp), Alignment.CenterVertically,
            ) {
                Column(Modifier.weight(1f)) {
                    Text(conversation.title.run { why ?: describe(LocalResources.current) }, style = Type.strong, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    val calls = pluralStringResource(R.plurals.history_calls, conversation.calls, conversation.calls)
                    val failed = stringResource(R.string.history_failed, conversation.failed)
                    val start = DateUtils.getRelativeTimeSpanString(conversation.start, System.currentTimeMillis(), DateUtils.MINUTE_IN_MILLIS, DateUtils.FORMAT_ABBREV_RELATIVE)
                    Text(buildAnnotatedString {
                        append("${conversation.client} · $start · $calls")
                        if (conversation.failed > 0) {
                            append(" · ")
                            withStyle(SpanStyle(colors.fail)) { append(failed) }
                        }
                    }, style = Type.detail, color = colors.ink2)
                }
                Icon(painterResource(R.drawable.ic_chevron_right), null, Modifier.size(20.dp), colors.ink3)
            }
            DropdownMenu(hasMenu, { hasMenu = false }, containerColor = colors.surface) {
                DropdownMenuItem({ Text(stringResource(R.string.common_delete), color = colors.fail) }, {
                    hasMenu = false
                    delete()
                })
            }
        }
    }
}

/** Every call of one conversation, on the line. */
@Composable
fun ConversationPage(connector: Connector, id: String, go: (Route) -> Unit, back: () -> Unit) {
    val context = LocalContext.current
    // It may still be going on.
    val calls by produceState<List<Call>>(emptyList()) {
        while (true) {
            value = withContext(Dispatchers.IO) { connector.history.calls(id) }
            delay(2000)
        }
    }
    val first = calls.firstOrNull()
    Page(bar = {
        Bar(first?.client.orEmpty(), first?.let { DateFormat.getDateTimeInstance(DateFormat.MEDIUM, DateFormat.SHORT).format(Date(it.at)) }, back) {
            RoundButton(R.drawable.ic_share, stringResource(R.string.common_share), { context.share(connector.history.file(id), "text/plain") })
        }
    }) {
        item {
            Card {
                Column(Modifier.padding(vertical = 4.dp)) {
                    calls.forEachIndexed { i, call -> CallRow(call, i == 0, i == calls.lastIndex) { go(Route.Step(id, i)) } }
                }
            }
        }
    }
}

@Composable
private fun CallRow(call: Call, isFirst: Boolean, isLast: Boolean, open: () -> Unit) = Box(Modifier.clickable(onClick = open).padding(horizontal = 16.dp)) {
    Part({ Dot(if (call.isFailed) colors.fail else colors.liveFill) }, if (isFirst) Rail.NONE else Rail.PLAIN, if (isLast) Rail.NONE else Rail.PLAIN, lead = 10.dp) {
        Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp)) {
            Text(call.describe(LocalResources.current), Modifier.weight(1f), style = Type.strong)
            Text(DateFormat.getTimeInstance(DateFormat.MEDIUM).format(Date(call.at)), Modifier.padding(top = 4.dp), style = Type.stamp, color = colors.ink3)
        }
        call.why?.let { Text(it, style = Type.detail, color = colors.ink2) }
        if (call.isFailed) Text(call.answer, style = Type.detail, color = colors.fail, maxLines = 2, overflow = TextOverflow.Ellipsis)
    }
}

/** One call: what the AI sent, and what it got. */
@Composable
fun CallPage(connector: Connector, id: String, number: Int, back: () -> Unit) {
    val context = LocalContext.current
    val found by produceState<Call?>(null) { value = withContext(Dispatchers.IO) { connector.history.calls(id).getOrNull(number) } }
    val call = found
    Page(bar = { Bar(call?.describe(LocalResources.current).orEmpty(), back = back) }) {
        if (call == null) return@Page
        item {
            Card {
                Fact(stringResource(R.string.call_at), DateFormat.getDateTimeInstance(DateFormat.MEDIUM, DateFormat.MEDIUM).format(Date(call.at)), true)
                Fact(stringResource(R.string.call_took), stringResource(R.string.call_seconds, String.format(Locale.getDefault(), "%.1f", call.milliseconds / 1000.0)))
                call.why?.let { Fact(stringResource(R.string.call_why), it) }
            }
        }
        call.picture?.let { file ->
            item { Section(stringResource(R.string.call_picture)) }
            item {
                val image = remember(file) { BitmapFactory.decodeFile(file.path)?.asImageBitmap() }
                if (image == null) Card { Text(stringResource(R.string.call_picture_gone), Modifier.padding(horizontal = 16.dp, vertical = 18.dp), style = Type.body, color = colors.ink2) } else Card {
                    Image(image, null, Modifier.fillMaxWidth(), contentScale = ContentScale.FillWidth)
                    Entry(stringResource(R.string.call_picture_share), R.drawable.ic_share, isFirst = true, end = null) { context.share(file, "image/jpeg") }
                }
            }
        }
        item { Section(stringResource(R.string.call_sent, call.tool)) }
        item { Code(call.sent.ifEmpty { "–" }) }
        item { if (call.isFailed) Section(stringResource(R.string.call_returnedError), colors.fail) else Section(stringResource(R.string.call_returned)) }
        item { Code(call.answer.trimEnd()) }
    }
}

@Composable
private fun Fact(name: String, value: String, isFirst: Boolean = false) = Entry(name, value = value, isFirst = isFirst)

@Composable
private fun Code(text: String) = Card {
    SelectionContainer { Text(text, Modifier.padding(horizontal = 16.dp, vertical = 14.dp), style = Type.code) }
}

private fun Context.share(file: File, type: String) {
    val uri = FileProvider.getUriForFile(this, "$packageName.files", file)
    startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType(type).putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION), null))
}
