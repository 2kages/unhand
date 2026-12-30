import SwiftUI

/// One conversation: what it was about, who, when, and how far it came.
struct ConversationRow: View {
    let conversation: Conversation
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            Row(title: conversation.title, isStrong: true, end: .screen) { facts.type(.detail).foregroundStyle(.ink2) }
        }
        .buttonStyle(.row)
    }

    private var facts: Text {
        let text = Text(verbatim: "\(conversation.client) · \(conversation.end.ago) · \(say(.historySteps(n: conversation.calls)))")
        guard conversation.failed > 0 else { return text }
        return Text("\(text) · \(Text(.historyFailed(n: conversation.failed)).foregroundStyle(.fail))")
    }
}
