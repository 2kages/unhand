package com.twokages.unhand

/**
 * The AIs that the app can explain.
 *
 * [about]: what is true of this one, in a few words. [note]: what only some of its users need to know.
 * [page]: where it takes the address. [home]: where to talk with it. [help]: what to look at if it does not call.
 */
enum class Ai(val title: String?, val about: Int, val note: Int, val help: Int, val page: String? = null, val home: String? = null) {
    CHATGPT("ChatGPT", R.string.ai_chatgpt, R.string.guide_chatgpt_note, R.string.ob_try_help_at, "https://chatgpt.com/plugins", "https://chatgpt.com/"),
    CLAUDE("Claude", R.string.ai_claude, R.string.guide_claude_note, R.string.ob_try_help_plus, "https://claude.ai/customize/connectors", "https://claude.ai/new"),

    /** Any other one: it has no name here. */
    OTHER(null, R.string.ai_other_body, R.string.guide_other_note, R.string.ob_try_help_other),
}
