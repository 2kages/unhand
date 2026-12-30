import SwiftUI

/// All is ready: something to ask the AI for.
struct LastStep: View {
    let flow: SetupFlow
    @AppStorage("assistant") private var assistant = Assistant.chatGPT
    @State private var isCopied = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        StepPage(flow: flow) {
            BigNode(mark: .live)
            Intro(title: .obDoneTitle, text: .obDoneBody(ai: assistant.rawValue))
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    Text(.obDonePrompt).type(.bodyMedium).foregroundStyle(.ink)
                    Button {
                        UIPasteboard.general.string = String(localized: .obDonePrompt)
                        isCopied = true
                    } label: { Label { Text(isCopied ? .commonCopied : .commonCopy) } icon: { Image(systemName: isCopied ? "checkmark" : "doc.on.doc") } }
                        .buttonStyle(.small)
                }
                .padding(.horizontal, 16).padding(.vertical, 18)
            }
            Note(.neutral, "info.circle", .obDoneNoteIos)
        } dock: {
            Button {
                flow.go(.done)
                openURL(assistant.chat)
            } label: { Text(.obDoneOpen(ai: assistant.rawValue)) }.buttonStyle(.primary)
            Button { flow.go(.done) } label: { Text(.obDoneHome) }.buttonStyle(.plainInk)
        }
        .sensoryFeedback(.success, trigger: isCopied) { $1 }
        .task(id: isCopied) {
            try? await Task.sleep(for: .seconds(3))
            isCopied = false
        }
    }
}
