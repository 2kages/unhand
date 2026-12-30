import SwiftUI

/// Every step of one conversation, down the line, with what the AI saw.
struct ConversationView: View {
    let model: AppModel
    let conversation: Conversation
    @State private var calls: [Call] = []
    @State private var open: Call?
    @State private var isKeepOpen = false

    var body: some View {
        Page {
            if let end = calls.last?.at ?? Optional(conversation.end) {
                Intro(title: conversation.title, text: "\(conversation.client) · \(end.said(date: .abbreviated, time: .shortened)) · \(say(.historySteps(n: max(calls.count, conversation.calls))))")
            }
            if calls.contains(where: \.hasPicture) { KeepLine(keep: model.keep) { isKeepOpen = true } }
            if !calls.isEmpty {
                VStack(spacing: 0) {
                    ForEach(calls) { call in
                        Button { open = call } label: { step(call) }.buttonStyle(StepButtonStyle())
                    }
                }
                .padding(EdgeInsets(top: 2, leading: 16, bottom: 10, trailing: 16))
                .modifier(CardSurface())
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ShareLink(item: conversation.file) { Label { Text(.commonShare) } icon: { Image(systemName: "square.and.arrow.up") } } }
        .sheet(item: $open) { StepSheet(call: $0) }
        .sheet(isPresented: $isKeepOpen) { KeepSheet(model: model) }
        // It may still be going on.
        .task(id: model.keep) {
            while !Task.isCancelled {
                calls = await conversation.all()
                if open == nil, let index = Demo.step, calls.indices.contains(index) { open = calls[index] }
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func step(_ call: Call) -> some View {
        LinePart(above: call == calls.first ? .none : .plain, below: call == calls.last ? .none : .plain, top: 20, nodeHeight: 12) {
            Circle().fill(call.isFailed ? .fail : .liveFill).frame(width: 8, height: 8)
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 20) {
                    Text(call.title).type(.bodyMedium).foregroundStyle(.ink).frame(maxWidth: .infinity, alignment: .leading)
                    Text(call.at.said(date: .omitted, time: .standard)).type(.stamp).foregroundStyle(.ink3)
                }
                if let why = call.why { Text(why).type(.detail).foregroundStyle(.ink2) }
                if call.isFailed { Text(call.answer).type(.detail).foregroundStyle(.fail).lineLimit(2) }
                if let picture = call.picture {
                    if call.hasPicture {
                        Picture(file: picture, size: CGSize(width: 128, height: 277), corner: 16).padding(.top, 10).padding(.bottom, 8)
                    } else {
                        Label { Text(.picGone(keep: say(model.keep.name))) } icon: { Image(systemName: "photo") }
                            .type(.detail).foregroundStyle(.ink3).padding(.top, 6)
                    }
                }
            }
            .multilineTextAlignment(.leading)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// One step: what the AI saw, large, and the few facts. What it sent and got back is closed.
private struct StepSheet: View {
    let call: Call

    var body: some View {
        SheetPage(title: call.title) {
            if call.isFailed { Note(problem: call.answer) }
            if let picture = call.picture, call.hasPicture {
                Picture(file: picture, size: CGSize(width: 201, height: 435), corner: 26).frame(maxWidth: .infinity)
            }
            Card(inset: 16) {
                Fact(.callAt, call.at.said(date: .omitted, time: .standard))
                Fact(.callTook, say(.callSeconds(n: Call.seconds(Double(call.milliseconds) / 1000))))
                if let why = call.why { Fact(.callWhy, why) }
            }
            if let picture = call.picture, call.hasPicture {
                ShareLink(item: picture) { Label { Text(.callPictureShare) } icon: { Image(systemName: "square.and.arrow.up") } }.buttonStyle(.secondary)
            }
            Disclosure(title: .stepDetails) {
                tool.type(.label).foregroundStyle(.ink3)
                code(call.sent)
                Text(call.isFailed ? .callReturnedError : .callReturned).type(.label).foregroundStyle(call.isFailed ? .fail : .ink3)
                code(call.answer)
            }
        }
    }

    /// "The AI called phone_touch", with the name of the tool as a machine writes it.
    private var tool: Text {
        var text = AttributedString(localized: LocalizedStringResource.callSent(tool: call.tool).inLanguage)
        if let range = text.range(of: call.tool) { text[range].font = .custom("GeistMono-Medium", fixedSize: 13) }
        return Text(text)
    }

    private func code(_ text: String) -> some View {
        Text(text.isEmpty ? "–" : text).type(.code).foregroundStyle(.ink).textSelection(.enabled)
            .padding(.horizontal, 14).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
            .background(.raised, in: .rect(cornerRadius: Layout.inner))
    }
}

private struct StepButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1).animation(Motion.tap, value: configuration.isPressed)
    }
}
