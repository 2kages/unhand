import Foundation

/// The AIs that take an address. Known by name only: their logos are not ours to show. What is said of each comes from
/// ../docs/clients.md. The raw value is stored.
enum Assistant: String, CaseIterable {
    case chatGPT = "ChatGPT", claude = "Claude", claudeCode = "Claude Code", codex = "Codex", gemini = "Gemini", other

    var name: String { self == .other ? String(localized: .aiOther) : rawValue }

    /// How well it is known to work.
    var detail: LocalizedStringResource {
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

    /// The page that takes the address, and how to call it in short.
    var page: (url: URL, site: String)? {
        switch self {
        case .chatGPT: (URL(string: "https://chatgpt.com/plugins")!, "chatgpt.com/plugins")
        case .claude: (URL(string: "https://claude.ai/customize/connectors")!, "claude.ai")
        case .gemini: (URL(string: "https://gemini.google.com/app")!, "gemini.google.com")
        default: nil
        }
    }

    /// What to do on that page.
    var steps: [LocalizedStringResource] {
        switch self {
        case .chatGPT: [.guideChatgpt1, .guideChatgpt2, .guideChatgpt3, .guideChatgpt4]
        case .claude: [.guideClaude1, .guideClaude2, .guideClaude3]
        case .gemini: [.guideGemini1, .guideGemini2, .guideGemini3]
        case .other: [.guideOther1, .guideOther2]
        case .claudeCode, .codex: []
        }
    }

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
