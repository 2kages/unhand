import SwiftUI

/// The first request to the AI. When the history shows that the AI did something on this phone, setting up is done, and the page
/// says so.
struct TryStep: View {
    let model: AppModel
    let flow: SetupFlow
    @State private var isDone = false
    @State private var isCopied = false
    /// When the guide is opened again, what was done before doesn't count.
    @State private var start = Date.now
    @Environment(\.scenePhase) private var phase

    var body: some View {
        page
            .stepBar(flow, isDone: isDone, back: isDone ? nil : { flow.go(.add) }, later: isDone ? nil : flow.later)
            // The AI may have been at work while this app was not on the screen.
            .task(id: phase) { await look() }
            .task(id: model.status?.calls) { await look() }
            .task(id: isCopied) {
                try? await Task.sleep(for: .seconds(3))
                isCopied = false
            }
            .sensoryFeedback(.success, trigger: isCopied) { $1 }
            .sensoryFeedback(.success, trigger: isDone) { $1 }
    }

    @ViewBuilder private var page: some View {
        let assistant = model.assistant
        if isDone {
            StagePage(title: .obTryDone, text: .obDoneKeepIos) { BigMark() } dock: {
                Button { flow.next() } label: { Text(model.isNeedless(.away) ? .obDoneHome : .commonContinue) }.buttonStyle(.primary)
            }
        } else {
            StagePage(title: assistant.tryTitle, text: .obTryBodyIos) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        Node(mark: .passed)
                        Text(.addDone(ai: connected)).type(.headline).foregroundStyle(.ink)
                    }
                    .padding(.horizontal, 4)
                    DrawnRequest(text: .obTryPromptIos)
                }
                .modifier(StagePanel())
            } dock: {
                Button {
                    UIPasteboard.general.string = say(.obTryPromptIos)
                    isCopied = true
                    if let chat = assistant.chat { UIApplication.shared.open(chat) }
                } label: { CopyLabel(text: assistant.chat != nil ? .guideOpenIos(ai: assistant.name) : isCopied ? .commonCopied : .commonCopy) }
                    .buttonStyle(.primary)
                    .help([.init(.obTryHelp, assistant.help, .obTryHelpUnlocked)])
            }
        }
    }

    /// Under the name that it gave when it signed in, if the owner didn't pick one of those we know.
    private var connected: String {
        guard model.assistant == .other else { return model.assistant.name }
        return model.status?.grants?.max { $0.since < $1.since }?.name ?? model.assistant.name
    }

    private func look() async {
        if await model.services.history.latest(since: flow.isGuide ? start : .distantPast) != nil { isDone = true }
    }
}
