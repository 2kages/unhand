import SwiftUI

/// The latest conversations, on the first screen.
struct LatestSection: View {
    /// Another number: something new was done.
    let calls: Int?
    @State private var conversations: [Conversation]?

    var body: some View {
        Section("Lịch sử") {
            if let conversations {
                if conversations.isEmpty { Text("Mỗi cuộc trò chuyện với AI có dùng iPhone này sẽ hiện ở đây.").foregroundStyle(.secondary) }
                ForEach(conversations.prefix(5)) { ConversationRow(conversation: $0, all: $conversations) }
                if !conversations.isEmpty {
                    NavigationLink("Xem tất cả (\(conversations.count))") { HistoryView(calls: calls, conversations: $conversations) }
                }
            }
        }
        .task(id: calls) { conversations = await Conversation.all() }
    }
}

private struct HistoryView: View {
    let calls: Int?
    @Binding var conversations: [Conversation]?
    @State private var isDeletingAll = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List(conversations ?? []) { ConversationRow(conversation: $0, all: $conversations) }
            .navigationTitle("Lịch sử")
            .toolbar { Button("Xoá hết", role: .destructive) { isDeletingAll = true } }
            .alert("Xoá hết lịch sử?", isPresented: $isDeletingAll) {
                Button("Xoá hết", role: .destructive) {
                    Conversation.deleteAll()
                    conversations = []
                }
                Button("Huỷ", role: .cancel) {}
            } message: {
                Text("\(conversations?.count ?? 0) cuộc trò chuyện và mọi ảnh màn hình trong đó sẽ mất hẳn, không lấy lại được.")
            }
            .task(id: calls) { conversations = await Conversation.all() }
            .onChange(of: conversations?.isEmpty) { if conversations?.isEmpty == true { dismiss() } }
    }
}

/// A swipe to either side shows the button that deletes it.
private struct ConversationRow: View {
    let conversation: Conversation
    @Binding var all: [Conversation]?

    var body: some View {
        NavigationLink { ConversationView(conversation: conversation) } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(conversation.title).lineLimit(2)
                Text("\(conversation.client) · \(conversation.start, format: .relative(presentation: .named)) · \(conversation.calls) lần gọi")
                    .font(.subheadline).foregroundStyle(.secondary)
                if conversation.failed > 0 { Text("\(conversation.failed) lần lỗi").font(.subheadline).foregroundStyle(.red) }
            }
        }
        .swipeActions(edge: .leading, allowsFullSwipe: false) { delete }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) { delete }
    }

    private var delete: some View {
        Button("Xoá", systemImage: "trash", role: .destructive) {
            conversation.delete()
            all?.removeAll { $0.id == conversation.id }
        }
    }
}

/// Every call of one conversation.
private struct ConversationView: View {
    let conversation: Conversation
    @State private var calls: [Call] = []

    var body: some View {
        List(calls) { call in
            NavigationLink { CallView(call: call) } label: {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(call.at, format: .dateTime.hour().minute().second()).font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(call.did)
                        if let why = call.why { Text(why).font(.subheadline).foregroundStyle(.secondary) }
                        if call.isFailed { Text(call.answer).font(.subheadline).foregroundStyle(.red).lineLimit(2) }
                    }
                }
            }
        }
        .navigationTitle(conversation.client)
        .navigationSubtitle(Text(conversation.start, format: Date.FormatStyle(date: .abbreviated, time: .shortened)))
        .toolbar { ShareLink(item: conversation.file) }
        // It may still be going on.
        .task {
            while !Task.isCancelled {
                calls = await conversation.all()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }
}

/// One call: what the AI sent, and what it got.
private struct CallView: View {
    let call: Call

    var body: some View {
        List {
            Section {
                LabeledContent("Lúc", value: call.at, format: Date.FormatStyle(date: .abbreviated, time: .standard))
                LabeledContent("Mất") { Text("\(Double(call.milliseconds) / 1000, format: .number.precision(.fractionLength(1))) giây") }
                if let why = call.why { LabeledContent("Để làm gì", value: why) }
            }
            if let picture = call.picture {
                Section("Ảnh") {
                    if let image = UIImage(contentsOfFile: picture.path) {
                        Image(uiImage: image).resizable().scaledToFit().listRowInsets(EdgeInsets())
                        ShareLink("Chia sẻ ảnh", item: picture)
                    } else {
                        Text("Ảnh cũ đã xoá để có chỗ cho ảnh mới.").foregroundStyle(.secondary)
                    }
                }
            }
            Section("AI gọi \(call.tool)") { code(call.sent) }.textCase(nil)
            Section(call.isFailed ? "Trả về (lỗi)" : "Trả về") { code(call.answer) }.textCase(nil)
        }
        .navigationTitle(call.did)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func code(_ text: String) -> some View {
        Text(text).font(.footnote.monospaced()).textSelection(.enabled)
    }
}
