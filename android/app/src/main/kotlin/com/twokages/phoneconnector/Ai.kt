package com.twokages.phoneconnector

/**
 * The AIs that the app can explain. The names of buttons in [steps] are those that their pages show, in English.
 *
 * [site]: the page where it takes the address, as the owner would type it, [page]: its full address. [home]: where to
 * talk with it. [help]: what to look at if it does not call.
 */
enum class Ai(
    val title: String?, val about: Int, val steps: List<Int>, val note: Int, val help: Int,
    val site: String? = null, val page: String? = null, val home: String? = null, private val command: String? = null,
) {
    CHATGPT(
        "ChatGPT", R.string.ai_chatgpt, listOf(R.string.guide_chatgpt_1, R.string.guide_chatgpt_2, R.string.guide_chatgpt_3),
        R.string.guide_chatgpt_note, R.string.ob_try_help_at, "chatgpt.com/plugins", "https://chatgpt.com/plugins", "https://chatgpt.com/",
    ),
    CLAUDE(
        "Claude", R.string.ai_claude, listOf(R.string.guide_claude_1, R.string.guide_claude_2),
        R.string.guide_claude_note, R.string.ob_try_help_plus, "claude.ai", "https://claude.ai/customize/connectors", "https://claude.ai/new",
    ),
    CLAUDE_CODE(
        "Claude Code", R.string.ai_claudecode, emptyList(), R.string.guide_claudecode_note, R.string.ob_try_help_command,
        command = "claude mcp add --transport http --scope user phone",
    ),
    CODEX(
        "Codex", R.string.ai_codex, emptyList(), R.string.guide_codex_note, R.string.ob_try_help_command,
        command = "codex mcp add phone --url",
    ),
    GEMINI(
        "Gemini", R.string.ai_gemini, listOf(R.string.guide_gemini_1, R.string.guide_gemini_2, R.string.guide_gemini_3),
        R.string.guide_gemini_note, R.string.ob_try_help_at, "gemini.google.com", "https://gemini.google.com/app", "https://gemini.google.com/app",
    ),

    /** Any other one: it has no name here. */
    OTHER(null, R.string.ai_other_body, listOf(R.string.guide_other_1, R.string.guide_other_2), R.string.guide_other_note, R.string.ob_try_help_other);

    /** What to run in a terminal to add [address]. As secret as the address. Null: this one is not added that way. */
    fun command(address: String) = command?.let { "$it $address" }
}
