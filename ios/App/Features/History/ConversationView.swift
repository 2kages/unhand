import SwiftUI

/// Every call of one conversation, down the line.
struct ConversationView: View {
    let conversation: Conversation
    let open: (Route) -> Void
    @State private var calls: [Call] = []

    var body: some View {
        Page {
            if !calls.isEmpty {
                VStack(spacing: 0) {
                    ForEach(calls) { call in
                        Button { open(.call(call)) } label: { row(call) }.buttonStyle(CallButtonStyle())
                    }
                }
                .padding(EdgeInsets(top: 2, leading: 16, bottom: 10, trailing: 16))
                .modifier(CardSurface())
            }
        }
        .pageTitle(conversation.client, subtitle: conversation.start.formatted(date: .abbreviated, time: .shortened))
        .toolbar { ShareLink(item: conversation.file) { Label { Text(.commonShare) } icon: { Image(systemName: "square.and.arrow.up") } } }
        // It may still be going on.
        .task {
            while !Task.isCancelled {
                calls = await conversation.all()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func row(_ call: Call) -> some View {
        LinePart(above: call == calls.first ? .none : .plain, below: call == calls.last ? .none : .plain, top: 20, nodeHeight: 12) {
            Circle().fill(call.isFailed ? .fail : .liveFill).frame(width: 8, height: 8)
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 20) {
                    Text(call.title).type(.bodyMedium).foregroundStyle(.ink).frame(maxWidth: .infinity, alignment: .leading)
                    Text(call.at, format: .dateTime.hour().minute().second()).type(.stamp).foregroundStyle(.ink3)
                }
                if let why = call.why { Text(why).type(.detail).foregroundStyle(.ink2) }
                if call.isFailed { Text(call.answer).type(.detail).foregroundStyle(.fail).lineLimit(2) }
            }
            .multilineTextAlignment(.leading)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

private struct CallButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1).animation(Motion.tap, value: configuration.isPressed)
    }
}
