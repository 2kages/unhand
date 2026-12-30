import AppIntents

/// "Hey Siri, AI": lets the AI use the phone, and has ChatGPT say hello and listen in the background. Siri's other names for this
/// app stand in `project.yml`, and what else can be said in each language in `AppShortcuts.strings`.
struct Talk: AppIntent {
    static let title: LocalizedStringResource = "Nói chuyện với AI"
    /// Without the word "iPhone": Apple refuses the app for it (error 90626).
    static let description = IntentDescription("Cho AI điều khiển máy này, mở ChatGPT Voice, chào để nó trả lời ngay, rồi để nó chạy nền.")
    /// No app can be opened on a locked phone.
    static let authenticationPolicy = IntentAuthenticationPolicy.requiresLocalDeviceAuthentication

    func perform() async throws -> some IntentResult & OpensIntent {
        try await Model.shared.talk()
        return .result(opensIntent: OpenURLIntent(URL(string: "https://chatgpt.com/voice")!))
    }
}

struct Shortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: Talk(),
            phrases: ["\(.applicationName)", "Bật \(.applicationName)", "Nói chuyện với \(.applicationName)"],
            shortTitle: "Nói chuyện với AI",
            systemImageName: "waveform"
        )
    }
}

/// What Siri says when it fails.
extension Core.Failure: CustomLocalizedStringResourceConvertible {
    var localizedStringResource: LocalizedStringResource { "\(Words.explain(why))" }
}
