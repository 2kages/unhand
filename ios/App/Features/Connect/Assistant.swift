import Foundation

/// The AIs that the app offers to connect (../docs/clients.md says what was tried with each). Known by name only: their logos are not
/// ours to show. The raw value is stored.
enum Assistant: String, CaseIterable, Identifiable {
    case chatGPT = "ChatGPT", claude = "Claude", gemini = "Gemini", other

    var id: Self { self }
    var name: String { self == .other ? say(.aiOther) : rawValue }

    /// What is true of this one, in a few words.
    var tag: LocalizedStringResource {
        switch self {
        case .chatGPT: .aiChatgpt
        case .claude: .aiClaudeIos
        case .gemini: .aiGemini
        case .other: .aiOtherBody
        }
    }

    // MARK: adding the address

    var addTitle: LocalizedStringResource { self == .other ? .guideOtherTitle : .guideConnect(ai: name) }

    /// The page that takes the address.
    var page: URL? {
        switch self {
        case .chatGPT: URL(string: "https://chatgpt.com/plugins")
        case .claude: URL(string: "https://claude.ai/customize/connectors")
        case .gemini: URL(string: "https://gemini.google.com/")
        case .other: nil
        }
    }

    /// Google takes the address only on a computer.
    var isAddedOnComputer: Bool { self == .gemini }

    /// The app of ChatGPT takes the links to its site, but has no such page. The sites of ChatGPT and Claude let a link that ends like
    /// this stay in the browser (`apple-app-site-association`).
    var pageInBrowser: URL? { page.flatMap { URL(string: $0.absoluteString + "#no_universal_links") } }

    /// What to do there, for those without pictures of it.
    var lines: [LocalizedStringResource] {
        switch self {
        case .chatGPT: []
        case .claude: [.guideClaude1, .guideClaude2, .guideClaude3Ios, .guideOther3]
        case .gemini: [.guideGemini1, .guideGemini2, .guideGemini3, .guideOther3]
        case .other: [.guideOther1, .guideOther2, .guideOther3]
        }
    }

    var note: LocalizedStringResource {
        switch self {
        case .chatGPT: .guideChatgptNote
        case .claude: .guideClaudeNoteIos
        case .gemini: .guideGeminiNote
        case .other: .guideOtherNoteIos
        }
    }

    var waiting: LocalizedStringResource { self == .other ? .obTryWaitingOther : .obTryWaiting(ai: name) }

    // MARK: the first request

    var tryTitle: LocalizedStringResource { self == .other ? .obTryTitleOther : .obTryTitle(ai: name) }

    /// Where to talk to it. Opens its app, if the phone has it. Nil: not known.
    var chat: URL? {
        switch self {
        case .chatGPT: URL(string: "https://chatgpt.com/")
        case .claude: URL(string: "https://claude.ai/new")
        case .gemini: URL(string: "https://gemini.google.com/app")
        case .other: nil
        }
    }

    /// What to look at first if nothing happens.
    var help: LocalizedStringResource {
        switch self {
        case .chatGPT, .gemini: .obTryHelpAt
        case .claude: .obTryHelpPlus
        case .other: .obTryHelpOther
        }
    }
}
