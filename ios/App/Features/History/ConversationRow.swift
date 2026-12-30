import SwiftUI

/// A swipe to either side shows the button that deletes it.
struct ConversationRow: View {
    let conversation: Conversation
    @Binding var all: [Conversation]?
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            Row(title: conversation.title, isStrong: true, end: .screen) { facts.type(.detail).foregroundStyle(.ink2) }
        }
        .buttonStyle(.row)
        .swipeActions(edge: .leading, allowsFullSwipe: false) { delete }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) { delete }
    }

    private var facts: Text {
        let when = conversation.start.formatted(.relative(presentation: .named))
        let text = Text(verbatim: "\(conversation.client) · \(when) · \(String(localized: .historyCalls(n: conversation.calls)))")
        guard conversation.failed > 0 else { return text }
        return Text("\(text) · \(Text(.historyFailed(n: conversation.failed)).foregroundStyle(.fail))")
    }

    private var delete: some View {
        Button(role: .destructive) {
            conversation.delete()
            all?.removeAll { $0.id == conversation.id }
        } label: { Label { Text(.commonDelete) } icon: { Image(systemName: "trash") } }
            .tint(.failFill)
    }
}
