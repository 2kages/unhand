import SwiftUI

/// Every conversation.
struct HistoryView: View {
    let model: AppModel
    @Binding var conversations: [Conversation]?
    let open: (Conversation) -> Void
    @State private var isDeletingAll = Demo.shows("his-delete")
    @State private var isKeepOpen = Demo.shows("his-keep")

    var body: some View {
        let isEmpty = conversations?.isEmpty == true
        // A list, for the swipe that deletes one.
        List {
            Section {
                LargeTitle(text: .historyTitle) { if conversations?.isEmpty == false { menu } }.plainRow()
            }
            .listSectionMargins(.horizontal, Layout.margin)
            Section {
                if isEmpty { empty.plainRow() }
                ForEach(conversations ?? []) { conversation in
                    ConversationRow(conversation: conversation) { open(conversation) }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) { delete(conversation) }
                        .cardRow(isFirst: conversation == conversations?.first, isLast: conversation == conversations?.last)
                }
            } footer: {
                if conversations?.isEmpty == false {
                    KeepLine(before: .historyOnPhoneIos, keep: model.keep) { isKeepOpen = true }.listRowInsets(EdgeInsets())
                }
            }
            .listSectionMargins(.horizontal, Layout.margin)
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(Layout.cardGap)
        .contentMargins(.top, 0, for: .scrollContent)
        .environment(\.defaultMinListRowHeight, 0)
        .scrollContentBackground(.hidden)
        .background(Color.page)
        .sheet(isPresented: $isKeepOpen) { KeepSheet(model: model) }
        .alert(Text(.historyDeleteAllAsk), isPresented: $isDeletingAll) {
            Button(role: .destructive) {
                model.services.history.deleteAll()
                conversations = []
            } label: { Text(.historyDeleteAll) }
            Button(role: .cancel) {} label: { Text(.commonCancel) }
        } message: {
            Text(.historyDeleteAllBody(n: conversations?.count ?? 0))
        }
        .sensoryFeedback(.warning, trigger: isDeletingAll) { $1 }
    }

    private var menu: some View {
        Menu {
            Button { isKeepOpen = true } label: {
                Text(verbatim: say(.picsTitle))
                Text(verbatim: say(model.keep.name))
            }
            Button(role: .destructive) { isDeletingAll = true } label: { Label { Text(verbatim: say(.historyDeleteAll)) } icon: { Image(systemName: "trash") } }
        } label: {
            Image(systemName: "ellipsis").font(.system(size: 17, weight: .semibold)).foregroundStyle(.ink).frame(width: 44, height: 44)
        }
        .glassEffect(.regular.interactive(), in: .circle)
        .padding(.top, -3)
    }

    private var empty: some View {
        VStack(spacing: 6) {
            Text(.historyEmptyTitle).type(.headline).foregroundStyle(.ink)
            Text(.homeRecentEmpty).type(.body).foregroundStyle(.ink2)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity).padding(.horizontal, 16).padding(.vertical, 60)
        .accessibilityElement(children: .combine)
    }

    private func delete(_ conversation: Conversation) -> some View {
        Button(role: .destructive) {
            conversation.delete()
            conversations?.removeAll { $0.id == conversation.id }
        } label: { Label { Text(verbatim: say(.commonDelete)) } icon: { Image(systemName: "trash") } }
            .tint(.failFill)
    }
}

/// How long screenshots stay, where they are, with the way to change it.
struct KeepLine: View {
    var before: LocalizedStringResource?
    let keep: Keep
    let change: () -> Void

    var body: some View {
        let rule = Text(.picsRule(keep: say(keep.name))), link = Text(.picsChange).underline().foregroundStyle(.ink)
        Button(action: change) {
            (before.map { Text("\(Text($0)) \(rule) \(link)") } ?? Text("\(rule) \(link)"))
                .type(.detail).foregroundStyle(.ink3).multilineTextAlignment(.leading)
                .padding(.horizontal, 16).padding(.vertical, 4).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct KeepSheet: View {
    let model: AppModel

    var body: some View {
        SheetPage(.picsTitle) {
            Text(.picsBody).type(.body).foregroundStyle(.ink2)
            Choices(all: Keep.allCases, now: model.keep, name: { say($0.name) }) { keep in Task { await model.keep(keep) } }
        }
    }
}

extension View {
    /// A row of the list that looks like one of a `Card`.
    func cardRow(isFirst: Bool, isLast: Bool) -> some View {
        listRowInsets(EdgeInsets()).listRowSeparator(.hidden).listRowBackground(CardRowBackground(isFirst: isFirst, isLast: isLast))
    }

    /// A row of the list that looks like none.
    func plainRow() -> some View {
        listRowInsets(EdgeInsets()).listRowSeparator(.hidden).listRowBackground(Color.clear)
    }
}
