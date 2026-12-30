import SwiftUI

/// Every conversation.
struct HistoryView: View {
    let history: History
    @Binding var conversations: [Conversation]?
    let open: (Route) -> Void
    @State private var isDeletingAll = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section {
                ForEach(conversations ?? []) { conversation in
                    ConversationRow(conversation: conversation, all: $conversations) { open(.conversation(conversation)) }
                        .cardRow(isFirst: conversation == conversations?.first, isLast: conversation == conversations?.last)
                }
            } footer: {
                Text(.historyOnPhone).type(.detail).foregroundStyle(.ink3)
            }
            .listSectionMargins(.horizontal, Layout.margin)
        }
        .listStyle(.insetGrouped)
        .contentMargins(.top, 4, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .background(Color.page)
        .pageTitle(.historyTitle)
        .toolbar { Button { isDeletingAll = true } label: { Text(.historyDeleteAll).type(.button).foregroundStyle(.fail) } }
        .alert(Text(.historyDeleteAllAsk), isPresented: $isDeletingAll) {
            Button(role: .destructive) {
                history.deleteAll()
                conversations = []
            } label: { Text(.historyDeleteAll) }
            Button(role: .cancel) {} label: { Text(.commonCancel) }
        } message: {
            Text(.historyDeleteAllBody(n: conversations?.count ?? 0))
        }
        .sensoryFeedback(.warning, trigger: isDeletingAll) { $1 }
        .task(id: conversations == nil) { if conversations != nil, Demo.shows("history-delete") { isDeletingAll = true } }
        .onChange(of: conversations?.isEmpty) { if conversations?.isEmpty == true { dismiss() } }
    }
}
