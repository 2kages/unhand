import SwiftUI

/// The latest conversations, on the first screen.
struct RecentSection: View {
    @Binding var conversations: [Conversation]?
    let open: (Route) -> Void

    var body: some View {
        Section {
            if let conversations {
                if conversations.isEmpty {
                    Text(.homeRecentEmpty).type(.body).foregroundStyle(.ink2).padding(.horizontal, 16).padding(.vertical, 18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .cardRow(isFirst: true, isLast: true)
                } else {
                    ForEach(conversations.prefix(5)) { conversation in
                        ConversationRow(conversation: conversation, all: $conversations) { open(.conversation(conversation)) }
                            .cardRow(isFirst: conversation == conversations.first, isLast: false)
                    }
                    Button { open(.history) } label: { Row(nil, .homeRecentAll(n: conversations.count), end: .screen) }
                        .cardRow(isFirst: false, isLast: true)
                }
            }
        } header: {
            Text(.homeRecent).type(.label).foregroundStyle(.ink3).textCase(nil).padding(.top, 8)
        }
        .listSectionMargins(.horizontal, Layout.margin)
    }
}

extension View {
    /// A row of the list that looks like one of a `Card`.
    func cardRow(isFirst: Bool, isLast: Bool) -> some View {
        listRowInsets(EdgeInsets()).listRowSeparator(.hidden).listRowBackground(CardRowBackground(isFirst: isFirst, isLast: isLast))
    }
}
