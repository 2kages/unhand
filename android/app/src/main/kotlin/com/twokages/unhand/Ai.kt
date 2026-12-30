package com.twokages.unhand

/**
 * The AIs that the app can explain.
 *
 * [about]: what is true of this one, in a few words. [note]: what only some of its users need to know.
 * [page]: where it takes the address. [home]: where to talk with it. [help]: what to look at if it does not call.
 */
enum class Ai(
    val title: String?, val about: Int, val note: Int, val help: Int,
    val page: String? = null, val home: String? = null, private val command: String? = null,
) {
    CHATGPT("ChatGPT", R.string.ai_chatgpt, R.string.guide_chatgpt_note, R.string.ob_try_help_at, "https://chatgpt.com/plugins", "https://chatgpt.com/"),
    CLAUDE("Claude", R.string.ai_claude, R.string.guide_claude_note, R.string.ob_try_help_plus, "https://claude.ai/customize/connectors", "https://claude.ai/new"),
    CLAUDE_CODE("Claude Code", R.string.ai_claudecode, R.string.guide_claudecode_note, R.string.ob_try_help_command, command = "claude mcp add --transport http --scope user phone"),
    CODEX("Codex", R.string.ai_codex, R.string.guide_codex_note, R.string.ob_try_help_command, command = "codex mcp add phone --url"),
    GEMINI("Gemini", R.string.ai_gemini, R.string.guide_gemini_note, R.string.ob_try_help_at, "https://gemini.google.com/app", "https://gemini.google.com/app"),

    /** Any other one: it has no name here. */
    OTHER(null, R.string.ai_other_body, R.string.guide_other_note, R.string.ob_try_help_other);

    /** It runs on a computer, and is given the address by a command there. */
    val isCommand get() = command != null

    /** What to run in a terminal to add [address]. As secret as the address. Null: this one is not added that way. */
    fun command(address: String) = command?.let { "$it $address" }
}
