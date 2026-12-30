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

    var body: some View {
        page
            .stepBar(flow, isDone: done != nil, back: done == nil ? { flow.go(.add) } : nil, later: done == nil ? flow.later : nil)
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

    @ViewBuilder private var page: some View {
        let assistant = model.assistant
        if let done {
            StagePage(title: .obTryDone, text: .obDoneKeepIos) {
                Won(client: done.client, calls: done.calls.map { ($0.title, Double($0.milliseconds) / 1000) })
            } dock: {
                Button { flow.next() } label: { Text(.obDoneHome) }.buttonStyle(.primary)
            }
        } else {
            StagePage(title: assistant.tryTitle, text: assistant.command == nil ? .obTryBody : .obTryBodyComputer,
                      question: .init(.obTryHelp, assistant.help, .obTryHelpUnlocked)) {
                VStack(alignment: .leading, spacing: 10) {
                    DrawnRequest(text: .obTryPrompt)
                    WaitingLine(text: assistant == .other ? .obTryWaitingOther : .obTryWaiting(ai: assistant.name)).padding(.horizontal, 4)
                }
                .modifier(StagePanel())
            } dock: {
                Button {
                    UIPasteboard.general.string = String(localized: .obTryPrompt)
                    isCopied = true
                    if let chat = assistant.chat { UIApplication.shared.open(chat) }
                } label: { Text(assistant.chat != nil ? .obTryGo(ai: assistant.name) : isCopied ? .commonCopied : .obTryCopy) }.buttonStyle(.primary)
            }
        }
    }

    private func look() async {
        if let latest = await model.services.history.latest(since: flow.isGuide ? start : .distantPast) { done = latest }
    }
}

/// Who called, and its latest calls.
private struct Won: View {
    let client: String, calls: [(title: String, seconds: Double)]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Node(mark: .live)
                Text(verbatim: client).type(.headline).foregroundStyle(.ink)
            }
            .padding(.horizontal, 4)
            DrawnCalls(calls: calls).padding(.horizontal, 14).padding(.vertical, 4).background(.surface, in: .rect(cornerRadius: 16))
        }
        .accessibilityElement(children: .combine)
        .modifier(StagePanel())
    }
}
