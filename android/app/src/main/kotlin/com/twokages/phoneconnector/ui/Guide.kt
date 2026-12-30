package com.twokages.phoneconnector.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.twokages.phoneconnector.Connector
import com.twokages.phoneconnector.R

/** How to give an AI the address. [page]: where that is done, [home]: where to talk with it. The names of buttons are those that the pages show in English. */
enum class Guide(val ai: String, val site: String, val page: String, val home: String, val steps: List<Int>, val note: Int) {
    CHATGPT("ChatGPT", "chatgpt.com/plugins", "https://chatgpt.com/plugins", "https://chatgpt.com/", listOf(R.string.guide_chatgpt_1, R.string.guide_chatgpt_2, R.string.guide_chatgpt_3, R.string.guide_chatgpt_4), R.string.guide_chatgpt_note),
    CLAUDE("Claude", "claude.ai", "https://claude.ai/customize/connectors", "https://claude.ai/", listOf(R.string.guide_claude_1, R.string.guide_claude_2, R.string.guide_claude_3), R.string.guide_claude_note),
    GEMINI("Gemini", "gemini.google.com", "https://gemini.google.com/app", "https://gemini.google.com/app", listOf(R.string.guide_gemini_1, R.string.guide_gemini_2, R.string.guide_gemini_3), R.string.guide_gemini_note),
}

fun LazyListScope.guide(guide: Guide, choose: (Guide) -> Unit) {
    item {
        SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth()) {
            Guide.entries.forEachIndexed { i, it ->
                SegmentedButton(
                    it == guide, { choose(it) }, SegmentedButtonDefaults.itemShape(i, Guide.entries.size), icon = {},
                    colors = SegmentedButtonDefaults.colors(
                        activeContainerColor = colors.ink, activeContentColor = colors.onInk, activeBorderColor = colors.outline,
                        inactiveContainerColor = colors.page, inactiveContentColor = colors.ink, inactiveBorderColor = colors.outline,
                    ),
                ) { Text(it.ai, style = Type.detail.copy(fontWeight = Type.strong.fontWeight)) }
            }
        }
    }
    item {
        Card {
            Column(Modifier.padding(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 12.dp)) {
                guide.steps.forEachIndexed { i, step ->
                    Part({ NodeMark(Node.NEXT, i + 1) }, if (i == 0) Rail.NONE else Rail.PLAIN, if (i == guide.steps.lastIndex) Rail.NONE else Rail.PLAIN) {
                        Text(stringResource(step), Modifier.padding(bottom = 4.dp), style = Type.body)
                    }
                }
            }
        }
    }
    item {
        val uri = LocalUriHandler.current
        BigButton(stringResource(R.string.guide_open, guide.site), Modifier.fillMaxWidth(), Look.SECONDARY, icon = R.drawable.ic_arrow_outward) { uri.openUri(guide.page) }
    }
    item { Note(null, stringResource(guide.note), if (guide == Guide.CHATGPT) Tone.WAIT else Tone.NEUTRAL) }
}

@Composable
fun GuidePage(connector: Connector, back: () -> Unit) {
    val account by connector.account.collectAsState()
    var guide by rememberSaveable { mutableStateOf(Guide.CHATGPT) }
    Page(bar = { Bar(stringResource(R.string.guide_title), back = back) }) {
        guide(guide) { guide = it }
        item { AddressCard(account) }
    }
}
