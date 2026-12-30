import SwiftUI

/// What it is for. The only thing that is checked before the owner starts is iOS.
struct WelcomeStep: View {
    let model: AppModel
    let flow: SetupFlow
    @State private var isListOpen = Demo.shows("ob-which")
    @State private var isLanguageOpen = Demo.shows("ob-welcome-lang")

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
            } else {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { isLanguageOpen = true } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "globe").font(.system(size: 15, weight: .medium)).foregroundStyle(.ink2)
                            Text(verbatim: Language.now.name).type(.button)
                        }
                        .fixedSize()
                    }
                    .accessibilityLabel(Text("\(Text(.settingsLanguage)), \(Language.now.name)"))
                }
            }
        }
        .sheet(isPresented: $isListOpen) {
            SheetPage(.whichTitle) {
                Card(inset: 16) {
                    ForEach(Assistant.allCases) { Row(title: $0.name, isStrong: true, value: say($0.tag)) {} }
                }
                Text(.obConnectSees).type(.detail).foregroundStyle(.ink2)
            }
        }
        .sheet(isPresented: $isLanguageOpen) { LanguageSheet() }
    }

    /// What an AI does with one request, as History shows it. The times of a tap and of typing are measured.
    private var calls: [(title: String, seconds: Double)] {
        [
            (say(.didOpen(app: say(.obDemoApp))), 2.0), (say(.didTapOn(name: say(.obDemoSearch))), 1.8),
            (say(.didType(text: say(.obDemoTyped))), 5.8), (say(.didScroll), 1.5),
            (say(.didTapOn(name: say(.obDemoFilter))), 1.8),
        ]
    }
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
