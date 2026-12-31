import Foundation

/// The AIs to add this phone to: those that a run of ours stands behind (../docs/clients.md), and any other. Known by name only: their
/// logos are not ours to show. The raw value is stored.
enum Assistant: String, CaseIterable, Identifiable {
    case chatGPT = "ChatGPT", claudeCode = "Claude Code", codex = "Codex", other

    var id: Self { self }
    var name: String { self == .other ? say(.aiOther) : rawValue }

    /// What is true of this one, in a few words.
    var tag: LocalizedStringResource {
        switch self {
        case .chatGPT: .aiChatgpt
        case .claudeCode: .aiClaudecode
        case .codex: .aiCodex
        case .other: .aiOtherBody
        }
    }

    // MARK: adding the address

    var addTitle: LocalizedStringResource {
        switch self {
        case .chatGPT: .guideConnect(ai: name)
        case .claudeCode, .codex: .guideCommandTitle
        case .other: .guideOtherTitle
        }
    }

    /// For an AI in the terminal of a computer: the command that adds the address.
    var command: ((_ address: String) -> String)? {
        switch self {
        case .claudeCode: { "claude mcp add --transport http --scope user phone \($0)" }
        case .codex: { "codex mcp add phone --url \($0)" }
        default: nil
        }
    }

    /// The page that takes the address.
    var page: URL? { self == .chatGPT ? URL(string: "https://chatgpt.com/plugins") : nil }

    /// The app of ChatGPT takes the links to its site, but has no such page. The site lets a link that ends like this stay in the
    /// browser (`apple-app-site-association`).
    var pageInBrowser: URL? { page.flatMap { URL(string: $0.absoluteString + "#no_universal_links") } }

    var note: LocalizedStringResource {
        switch self {
        case .chatGPT: .guideChatgptNote
        case .claudeCode: .guideClaudecodeNoteIos
        case .codex: .guideCodexNoteIos
        case .other: .guideOtherNoteIos
        }
    }

    var waiting: LocalizedStringResource { self == .other ? .obTryWaitingOther : .obTryWaiting(ai: name) }

    // MARK: the first request

    var tryTitle: LocalizedStringResource { self == .other ? .obTryTitleOther : .obTryTitle(ai: name) }

    /// Where to talk to it. Opens its app, if the phone has it. Nil: on a computer, or not known.
    var chat: URL? { self == .chatGPT ? URL(string: "https://chatgpt.com/") : nil }

    /// What to look at first if nothing happens.
    var help: LocalizedStringResource {
        switch self {
        case .chatGPT: .obTryHelpAt
        case .claudeCode, .codex: .obTryHelpCommand(ai: name)
        case .other: .obTryHelpOther
        }
    }
}
