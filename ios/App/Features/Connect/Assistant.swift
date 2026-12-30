import Foundation

/// The AIs that take an address. Known by name only: their logos are not ours to show. What is said of each comes from
/// ../docs/clients.md. The raw value is stored.
enum Assistant: String, CaseIterable {
    case chatGPT = "ChatGPT", claude = "Claude", claudeCode = "Claude Code", codex = "Codex", gemini = "Gemini", other

    var name: String { self == .other ? String(localized: .aiOther) : rawValue }

    /// What is true of this one, in a few words.
    var tag: LocalizedStringResource {
        switch self {
        case .chatGPT: .aiChatgpt
        case .claude: .aiClaude
        case .claudeCode: .aiClaudecode
        case .codex: .aiCodex
        case .gemini: .aiGemini
        case .other: .aiOtherBody
        }
    }

    // MARK: adding the address

    var addTitle: LocalizedStringResource { self == .other ? .guideTitle : .guideAdd(ai: name) }

    /// For an AI in the terminal of a computer: the command that adds the address. It is as secret as the address.
    var command: ((_ address: String) -> String)? {
        switch self {
        case .claudeCode: { "claude mcp add --transport http --scope user phone \($0)" }
        case .codex: { "codex mcp add phone --url \($0)" }
        default: nil
        }
    }

    /// The page that takes the address.
    var page: URL? {
        switch self {
        case .chatGPT: URL(string: "https://chatgpt.com/plugins")
        case .claude: URL(string: "https://claude.ai/customize/connectors")
        case .gemini: URL(string: "https://gemini.google.com/app")
        default: nil
        }
    }

    /// The apps of ChatGPT and Claude take the links to their sites, but have no such page. Both sites let a link that ends like this
    /// stay in the browser (`apple-app-site-association`).
    var pageInBrowser: URL? { page.flatMap { URL(string: $0.absoluteString + "#no_universal_links") } }

    var note: LocalizedStringResource {
        switch self {
        case .chatGPT: .guideChatgptNote
        case .claude: .guideClaudeNote
        case .claudeCode: .guideClaudecodeNote
        case .codex: .guideCodexNote
        case .gemini: .guideGeminiNote
        case .other: .guideOtherNote
        }
    }

    // MARK: the first request

    var tryTitle: LocalizedStringResource { self == .other ? .obTryTitleOther : .obTryTitle(ai: name) }

    /// Where to talk to it. Opens its app, if the phone has it. Nil: on a computer, or not known.
    var chat: URL? {
        switch self {
        case .chatGPT: URL(string: "https://chatgpt.com/")
        case .claude: URL(string: "https://claude.ai/new")
        case .gemini: URL(string: "https://gemini.google.com/app")
        default: nil
        }
    }

    /// What to look at first if nothing happens.
    var help: LocalizedStringResource {
        switch self {
        case .chatGPT, .gemini: .obTryHelpAt
        case .claude: .obTryHelpPlus
        case .claudeCode, .codex: .obTryHelpCommand(ai: name)
        case .other: .obTryHelpOther
        }
    }
}
