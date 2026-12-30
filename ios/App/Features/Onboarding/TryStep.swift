import SwiftUI

/// The first request to the AI. When the history shows that the AI did something on this phone, setting up is done, and the page
/// says so.
struct TryStep: View {
    let model: AppModel
    let flow: SetupFlow
    @State private var done: (client: String, calls: [Call])?
    @State private var isCopied = false
    /// When the guide is opened again, what was done before doesn't count.
    @State private var start = Date.now
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL

    var body: some View {
        let assistant = model.assistant
        StepPage(flow: flow, back: done == nil ? .add : nil, later: done == nil ? flow.later : nil) {
            if let done {
                BigNode(mark: .live)
                Intro(title: .obTryDone, text: .obTryDoneBody(ai: done.client))
                VStack(spacing: 0) {
                    ForEach(done.calls) { call in
                        LinePart(above: call == done.calls.first ? .none : .live, below: call == done.calls.last ? .none : .live, top: 20, nodeHeight: 12) {
                            Circle().fill(.liveFill).frame(width: 8, height: 8)
                        } content: {
                            HStack(alignment: .firstTextBaseline, spacing: 20) {
                                Text(call.title).type(.body).foregroundStyle(.ink).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                                Text(.callSeconds(n: CallView.seconds(Double(call.milliseconds) / 1000))).type(.stamp).foregroundStyle(.ink3)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                .padding(EdgeInsets(top: 4, leading: 16, bottom: 8, trailing: 16))
                .modifier(CardSurface())
                Card {
                    Row("square.grid.2x2", .obDoneKeepIos, isSmall: true)
                    Row("switch.2", .obDoneStop, isSmall: true)
                    Row("arrow.triangle.2.circlepath", .obDoneRestartIos, isSmall: true)
                    if assistant == .chatGPT {
                        NavigationLink { VoiceView() } label: { Row("person.wave.2", .homeTalkSetup, end: .screen) }.buttonStyle(.row)
                    }
                }
            } else {
                Intro(title: assistant.tryTitle, text: assistant.command == nil ? .obTryBody : .obTryBodyComputer(ai: assistant.name))
                Card { Text(.obTryPrompt).type(.bodyMedium).foregroundStyle(.ink).padding(.horizontal, 16).padding(.vertical, 18) }
                HStack(spacing: 12) {
                    Node(mark: .busy)
                    Text(.obTryWaiting).type(.body).foregroundStyle(.ink)
                }
                .padding(.horizontal, 6).padding(.vertical, 4)
                .accessibilityElement(children: .combine)
                SectionTitle(.obTryHelp)
                Card {
                    Row(assistant.command == nil ? "bubble.left.and.text.bubble.right" : "terminal", assistant.help, isSmall: true)
                    Row("lock", .obTryHelpIos, isSmall: true)
                    Row("arrow.triangle.2.circlepath", .obTryHelpAgain, isSmall: true)
                }
            }
        } dock: {
            if done != nil {
                Button { flow.next() } label: { Text(.obDoneHome) }.buttonStyle(.primary)
            } else {
                Button {
                    UIPasteboard.general.string = String(localized: .obTryPrompt)
                    isCopied = true
                    if let chat = assistant.chat { openURL(chat) }
                } label: { Text(assistant.chat != nil ? .obTryGo(ai: assistant.name) : isCopied ? .commonCopied : .obTryCopy) }.buttonStyle(.primary)
            }
        }
        // The AI may have been at work while this app was not on the screen.
        .task(id: phase) { await look() }
        .task(id: model.status?.calls) { await look() }
        .task(id: isCopied) {
            try? await Task.sleep(for: .seconds(3))
            isCopied = false
        }
        .sensoryFeedback(.success, trigger: isCopied) { $1 }
        .sensoryFeedback(.success, trigger: done != nil) { $1 }
    }

    private func look() async {
        if let latest = await model.services.history.latest(since: flow.isGuide ? start : .distantPast) { done = latest }
    }
}
