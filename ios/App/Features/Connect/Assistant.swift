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

    /// The id of its app for iPhone, if the setup may begin with it. Google takes the address only on a computer, so not with Gemini.
    var app: String? {
        switch self {
        case .chatGPT: "com.openai.chat"
        case .claude: "com.anthropic.claude"
        case .gemini, .other: nil
        }
    }

    // MARK: adding the address

    var addTitle: LocalizedStringResource { self == .other ? .guideOtherTitle : .guideConnect(ai: name) }

    /// The page that takes the address.
    var page: URL? {
        switch self {
        case .chatGPT: URL(string: "https://chatgpt.com/plugins")
        case .claude: URL(string: "https://claude.ai/customize/connectors?modal=add-custom-connector")
        case .gemini: URL(string: "https://gemini.google.com/")
        case .other: nil
        }
    }

    /// What the button says that it opens: for ChatGPT that is the website, see `pageToOpen`.
    var pageName: String { self == .chatGPT ? "chatgpt.com" : name }

    /// Google takes the address only on a computer.
    var isAddedOnComputer: Bool { self == .gemini }

    /// The app of Claude takes this very link, and without the app it is the website (`apple-app-site-association` of claude.ai). The app of
    /// ChatGPT takes the link of this page too, but a server is added on the website only, says OpenAI. A link that ends like this stays
    /// in the browser.
    var pageToOpen: URL? { self == .chatGPT ? page.flatMap { URL(string: $0.absoluteString + "#no_universal_links") } : page }

    /// What to do there, for those without pictures of it. What a page asks for by itself is not told.
    var lines: [LocalizedStringResource] {
        switch self {
        case .chatGPT: []
        case .claude: [.guideClaude1Ios, .guideOther2, .guideOther3]
        case .gemini: [.guideGemini1Ios, .guideOther2, .guideOther3]
        case .other: [.guideOther1, .guideOther2, .guideOther3]
        }
    }

    /// What most people ask here, behind "?".
    var question: Question {
        switch self {
        case .chatGPT: Question(.guideNoAddTitle, .guideNoAddBody)
        case .claude: Question(.guideMore, .guideClaudeNoteIos)
        case .gemini: Question(.guideMore, .guideGeminiNoteIos)
        case .other: Question(.guideMore, .guideOtherNoteIos)
        }
    }

    // MARK: the first request

    var tryTitle: LocalizedStringResource { self == .other ? .obTryTitleOther : .obTryTitle(ai: name) }

    /// Where to talk to it. These are the links that the apps take; without the app it is the website. Nil: not known.
    var chat: URL? {
        switch self {
        case .chatGPT: URL(string: "https://chatgpt.com/#native")
        case .claude: URL(string: "https://claude.ai/new")
        case .gemini: URL(string: "https://gemini.google.com/chat")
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
