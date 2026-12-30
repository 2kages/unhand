import Foundation

/// The AIs that take an address. Known by name only: their logos are not ours to show.
enum Assistant: String, CaseIterable {
    case chatGPT = "ChatGPT", claude = "Claude", gemini = "Gemini"

    /// Where it takes the address.
    var page: URL {
        switch self {
        case .chatGPT: URL(string: "https://chatgpt.com/plugins")!
        case .claude: URL(string: "https://claude.ai/customize/connectors")!
        case .gemini: URL(string: "https://gemini.google.com/app")!
        }
    }

    /// `page`, in short.
    var site: String {
        switch self {
        case .chatGPT: "chatgpt.com/plugins"
        case .claude: "claude.ai"
        case .gemini: "gemini.google.com"
        }
    }

    /// Where to talk to it. Opens its app, if the phone has it.
    var chat: URL {
        switch self {
        case .chatGPT: URL(string: "https://chatgpt.com/")!
        case .claude: URL(string: "https://claude.ai/new")!
        case .gemini: URL(string: "https://gemini.google.com/app")!
        }
    }

    var steps: [LocalizedStringResource] {
        switch self {
        case .chatGPT: [.guideChatgpt1, .guideChatgpt2, .guideChatgpt3, .guideChatgpt4]
        case .claude: [.guideClaude1, .guideClaude2, .guideClaude3]
        case .gemini: [.guideGemini1, .guideGemini2, .guideGemini3]
        }
    }

    var note: LocalizedStringResource {
        switch self {
        case .chatGPT: .guideChatgptNote
        case .claude: .guideClaudeNote
        case .gemini: .guideGeminiNote
        }
    }
}
