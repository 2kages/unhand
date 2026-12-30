package com.twokages.phoneconnector.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.twokages.phoneconnector.Account
import com.twokages.phoneconnector.Ai
import com.twokages.phoneconnector.Connector
import com.twokages.phoneconnector.R

val Ai.label @Composable get() = title ?: stringResource(R.string.ai_other)

/** What the page with its steps is called. */
val Ai.adding @Composable get() = if (title == null) stringResource(R.string.guide_title) else stringResource(R.string.guide_add, title)

/** Which AI it is to be. */
fun LazyListScope.choice(choose: (Ai) -> Unit) = item {
    Card {
        Ai.entries.forEachIndexed { i, ai -> Entry(ai.label, detail = stringResource(ai.about), isFirst = i == 0, isStrong = true) { choose(ai) } }
    }
}

/** How to give it the address. */
fun LazyListScope.steps(ai: Ai, account: Account) {
    item {
        val command = ai.command(account.address)
        val count = if (command != null) 2 else ai.steps.size + 1
        Card {
            Column(Modifier.padding(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 12.dp)) {
                if (command != null) {
                    Step(1, count, stringResource(R.string.guide_command)) { Command(command, ai.command(account.shown)!!) }
                    Step(2, count, stringResource(R.string.guide_command_run), stringResource(R.string.guide_command_run_body))
                } else {
                    Step(1, count, stringResource(R.string.guide_address), ai.site?.let { stringResource(R.string.ob_connect_computer, it) }) {
                        Address(account, ai.page?.let { stringResource(R.string.guide_go, ai.label) to it })
                    }
                    ai.steps.forEachIndexed { i, step ->
                        Step(i + 2, count, stringResource(step), isSentence = true) { ai.seen(account).getOrNull(i)?.let { rows -> Drawn { rows.forEach { it() } } } }
                    }
                }
            }
        }
    }
    item { Note(null, stringResource(ai.note), if (ai.steps.isEmpty()) Tone.NEUTRAL else Tone.WAIT) }
}

/**
 * What the owner will find on the AI's page at each step after the first, in the words of that page. Only for pages
 * that `docs/clients.md` describes.
 */
private fun Ai.seen(account: Account): List<List<@Composable () -> Unit>> = when (this) {
    Ai.CHATGPT -> listOf(
        listOf({ DrawnRow("Add custom MCP server", icon = R.drawable.ic_chevron_right) }),
        listOf({ DrawnRow("Server URL", account.relay.substringAfter("://") + "…") }, { DrawnRow("Authentication", "No authentication") }),
        listOf({ DrawnRow("I understand", icon = R.drawable.ic_check) }, { DrawnRow("Create as a plugin") }),
    )
    Ai.CLAUDE -> listOf(
        listOf({ DrawnRow("Add custom connector", icon = R.drawable.ic_chevron_right) }),
        listOf({ DrawnRow("Sign-in method", "No sign-in") }),
    )
    else -> emptyList()
}

/** [shown]: the command without most of the key, which nobody has to read. */
@Composable
private fun Command(command: String, shown: String) {
    Text(shown, Modifier.padding(top = 8.dp).fillMaxWidth().background(colors.raised, RoundedCornerShape(14.dp)).padding(horizontal = 14.dp, vertical = 11.dp), style = Type.code)
    SecretRow(command) { CopyButton(stringResource(R.string.guide_command_copy), command, it, Look.SECONDARY, isSmall = true, isSecret = true) }
    Text(stringResource(R.string.guide_command_warn), Modifier.padding(top = 10.dp, bottom = 10.dp), style = Type.detail, color = colors.ink3)
}

/** The list of AIs, from Home. */
@Composable
fun GuidePage(connector: Connector, go: (Route) -> Unit, back: () -> Unit) = Page(bar = { Bar(stringResource(R.string.guide_title), back = back) }) {
    choice {
        connector.ai = it
        go(Route.Add(it))
    }
}

@Composable
fun AddPage(connector: Connector, ai: Ai, back: () -> Unit) {
    val account by connector.account.collectAsState()
    Page(bar = { Bar(ai.adding, back = back) }) { steps(ai, account) }
}
