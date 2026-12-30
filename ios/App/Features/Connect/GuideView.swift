import SwiftUI

/// How to add the address to an AI.
struct GuideView: View {
    let address: String

    var body: some View {
        Page {
            GuideSteps()
            AddressCard(address: address)
        }
        .pageTitle(.guideTitle)
    }
}

/// The steps, for the AI that the owner picks.
struct GuideSteps: View {
    @AppStorage("assistant") private var stored = Assistant.chatGPT
    @Environment(\.openURL) private var openURL
    private var assistant: Assistant { Demo.assistant ?? stored }

    var body: some View {
        Picker(String("AI"), selection: Binding { assistant } set: { stored = $0 }) {
            ForEach(Assistant.allCases, id: \.self) { Text(verbatim: $0.rawValue) }
        }
        .pickerStyle(.segmented)
        StepsCard(steps: assistant.steps.enumerated().map { .init(mark: .next($0 + 1), title: String(localized: $1)) })
        Note(.wait, "info.circle", assistant.note)
        Button { openURL(assistant.page) } label: { Label { Text(.guideOpen(site: assistant.site)) } icon: { Image(systemName: "arrow.up.right") } }
            .buttonStyle(.secondary)
    }
}
