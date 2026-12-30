import AppIntents

/// "Hey Siri, AI": lets the AI use the phone, and has ChatGPT say hello and listen in the background. Siri's other names for this
/// app stand in Info.plist, and what else can be said in each language in AppShortcuts.xcstrings.
struct Talk: AppIntent {
    static let title = LocalizedStringResource("talk.title", defaultValue: "Talk to AI")
    /// Without the word "iPhone": Apple refuses the app for it (error 90626).
    static let description = IntentDescription(LocalizedStringResource(
        "talk.about",
        defaultValue: "Lets the AI control this device, opens ChatGPT Voice, says hello so it answers right away, then leaves it in the background."
    ))
    /// No app can be opened on a locked phone.
    static let authenticationPolicy = IntentAuthenticationPolicy.requiresLocalDeviceAuthentication
    static let voice = URL(string: "https://chatgpt.com/voice")!

    func perform() async throws -> some IntentResult & OpensIntent {
        try await AppModel.shared.talk()
        return .result(opensIntent: OpenURLIntent(Self.voice))
    }
}

struct Shortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: Talk(),
            phrases: ["\(.applicationName)", "Start \(.applicationName)", "Talk to \(.applicationName)"],
            shortTitle: LocalizedStringResource("talk.title", defaultValue: "Talk to AI"),
            systemImageName: "waveform"
        )
    }
}

/// What Siri says when it fails.
extension Core.Failure: CustomLocalizedStringResourceConvertible {
    var localizedStringResource: LocalizedStringResource { "\(explain(why))" }
}
