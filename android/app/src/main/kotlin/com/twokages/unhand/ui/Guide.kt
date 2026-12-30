package com.twokages.unhand.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withLink
import androidx.compose.ui.unit.dp
import com.twokages.unhand.Account
import com.twokages.unhand.Ai
import com.twokages.unhand.Connector
import com.twokages.unhand.R

val Ai.label @Composable get() = title ?: stringResource(R.string.ai_other)

/** Which AI it is to be. They are not equals: the words at the end of each row say what is true of that one. */
fun LazyListScope.choice(go: (Route) -> Unit, choose: (Ai) -> Unit) {
    item {
        Card { Ai.entries.forEachIndexed { i, ai -> Entry(ai.label, value = stringResource(ai.about), isFirst = i == 0, isStrong = true) { choose(ai) } } }
    }
    item {
        val link = TextLinkStyles(SpanStyle(textDecoration = TextDecoration.Underline))
        val privacy = stringResource(R.string.settings_privacy)
        Text(
            buildAnnotatedString {
                append(stringResource(R.string.ob_connect_sees) + " ")
                withLink(LinkAnnotation.Clickable("privacy", link) { go(Route.Privacy) }) { append(privacy) }
            },
            Modifier.padding(horizontal = 4.dp), style = Type.detail, color = colors.ink3,
        )
    }
}

/**
 * How to give [ai] the address: its page drawn in its own words, and a button that does the tedious part.
 * [added]: what follows once it is in. Null: nothing does, the owner only looks it up.
 */
@Composable
fun Adding(ai: Ai, account: Account, bar: @Composable () -> Unit, added: (() -> Unit)?) {
    val context = LocalContext.current
    val command = ai.command(account.address)
    // The button has done its part. Now the owner says when the address is in.
    var hasGone by rememberSaveable { mutableStateOf(false) }
    val first: @Composable (Look) -> Unit = { look ->
        val wide = Modifier.fillMaxWidth()
        when {
            command != null -> BigButton(stringResource(R.string.guide_command_send), wide, look) {
                context.shareText(command)
                hasGone = true
            }
            ai.page == null -> CopyButton(stringResource(R.string.home_address_copy), account.address, wide, look, isSecret = true, icon = null) { hasGone = true }
            else -> CopyButton(stringResource(R.string.guide_go, ai.label), account.address, wide, look, isSecret = true, icon = null) {
                context.browse(ai.page)
                hasGone = true
            }
        }
    }
    SetupPage(
        bar, if (command != null) stringResource(R.string.guide_command_title) else if (ai.title == null) stringResource(R.string.guide_title) else stringResource(R.string.guide_add, ai.title),
        stringResource(R.string.guide_secret), extra = { More(stringResource(if (command != null) R.string.guide_more else R.string.guide_help), stringResource(ai.note)) },
        dock = {
            if (hasGone && added != null) {
                BigButton(stringResource(R.string.ob_connect_added), Modifier.fillMaxWidth(), onClick = added)
                first(Look.PLAIN)
            } else {
                first(Look.PRIMARY)
                if (command != null) CopyButton(stringResource(R.string.guide_command_copy), command, Modifier.fillMaxWidth(), Look.PLAIN, isSecret = true, icon = null) { hasGone = true }
                else BigButton(stringResource(R.string.guide_computer), Modifier.fillMaxWidth(), Look.PLAIN) {
                    context.shareText(listOfNotNull(ai.page, account.address).joinToString("\n"))
                    hasGone = true
                }
            }
        },
    ) { shrink ->
        // The command without most of the key, which nobody has to read.
        if (command != null) Zoom(shrink) {
            Text(ai.command(account.shown)!!, Modifier.fillMaxWidth().background(colors.surface, RoundedCornerShape(14.dp)).padding(horizontal = 16.dp, vertical = 14.dp), style = Type.code)
        } else Pieces(ai.seen(), shrink)
    }
}

/**
 * What the owner finds on the page where [this] takes the address, in the words of that page: they are not translated.
 * The dot marks where the address goes, and what has to be chosen. ChatGPT's and Claude's pages we have seen; Gemini's
 * names come from Google's help page. `docs/clients.md` has the facts.
 */
@Composable
private fun Ai.seen(): List<Drawn> {
    val host = HOST.take(16) + "…"
    val at = At(stringResource(R.string.guide_at))
    val name = stringResource(R.string.common_app)
    val piece = { content: @Composable ColumnScope.() -> Unit -> Piece(content) }
    return when (this) {
        Ai.CHATGPT -> listOf(
            at, piece { Keys("Add", "Add custom MCP server") },
            piece {
                Field("Name", name)
                Field("Server URL", host, isTapped = true)
                Field("Authentication", "No authentication", isTapped = true)
            },
            // ChatGPT then asks for one more tap. What that button says is not written down anywhere, so none is drawn.
            piece { Keys("I understand", "Create as a plugin", isChecked = true) }, At(stringResource(R.string.guide_chatgpt_install)),
        )
        Ai.CLAUDE -> listOf(
            at, piece { Keys("+ Add", "Add custom connector") },
            piece {
                Bare(R.drawable.ic_language, host)
                Keys("Continue")
            },
            piece {
                Field("Sign-in method", "No sign-in", isTapped = true)
                Keys("Add")
            },
        )
        Ai.GEMINI -> listOf(
            at, piece { Keys("Settings", "Connected Apps") },
            piece {
                Text("Custom apps", Modifier.padding(horizontal = 4.dp), style = Type.label, color = colors.ink2)
                Bare(R.drawable.ic_language, host)
                Keys("Next")
            },
        )
        else -> {
            val (field, auth, none) = Triple(stringResource(R.string.guide_other_field), stringResource(R.string.guide_other_auth), stringResource(R.string.guide_other_none))
            listOf(piece { Field(field, host, isTapped = true) }, piece { Field(auth, none) })
        }
    }
}

/** The list of AIs, from Home. */
@Composable
fun GuidePage(connector: Connector, go: (Route) -> Unit, back: () -> Unit) = Page(bar = { Bar(stringResource(R.string.guide_title), back = back) }) {
    choice(go) {
        connector.ai = it
        go(Route.Add(it))
    }
}

@Composable
fun AddPage(connector: Connector, ai: Ai, back: () -> Unit) {
    val account by connector.account.collectAsState()
    Adding(ai, account, { Bar(stringResource(R.string.guide_title), back = back) }, added = null)
}
