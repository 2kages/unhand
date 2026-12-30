import SwiftUI

/// What it is for. The only thing that is checked before the owner starts is iOS.
struct WelcomeStep: View {
    let model: AppModel
    let flow: SetupFlow
    @State private var isListOpen = false

    var body: some View {
        let canPair = model.services.canPair
        StagePage(title: canPair ? .obWelcomeTitle : .obOldTitle,
                  text: canPair ? .obWelcomeBodyIos : .obOldBody(version: Demo.version ?? UIDevice.current.systemVersion)) {
            Example(calls: calls)
        } dock: {
            Button { flow.next() } label: { Text(.obWelcomeStart) }.buttonStyle(.primary).disabled(!canPair)
            Button { isListOpen = true } label: { Text(.obWelcomeWhich) }.buttonStyle(.plainInk)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Wordmark.item
            if flow.isGuide {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: flow.close) { Label { Text(.commonClose) } icon: { Image(systemName: "xmark") } }
                }
            }
        }
        .navigationDestination(isPresented: $isListOpen) {
            Page { AssistantList() }.pageTitle(.obWelcomeWhich)
        }
    }

    /// What an AI does with one request, as History shows it. The times of a tap and of typing are measured.
    private let calls: [(title: String, seconds: Double)] = [
        (String(localized: .didOpen(app: String(localized: .obDemoApp))), 2.0), (String(localized: .didTapOn(name: String(localized: .obDemoSearch))), 1.8),
        (String(localized: .didType(text: String(localized: .obDemoTyped))), 5.8), (String(localized: .didScroll), 1.5),
        (String(localized: .didTapOn(name: String(localized: .obDemoFilter))), 1.8),
    ]
}

private struct Example: View {
    let calls: [(title: String, seconds: Double)]
    @Environment(\.zoom) private var zoom

    var body: some View {
        VStack(spacing: 0) {
            DrawnRequest(text: .obDemoAsk)
            DrawnCalls(calls: calls, isWhole: true)
        }
        .environment(\.zoom, 1.3 * zoom)
        .accessibilityElement(children: .combine)
        .modifier(StagePanel())
    }
}
