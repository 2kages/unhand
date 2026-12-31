import SwiftUI

/// The AIs that can get in, one more, and the connection they come by.
struct AIView: View {
    let model: AppModel
    /// Nil: not read yet.
    let users: [User]?
    let open: (Route) -> Void
    let seeHistory: () -> Void
    @State private var shown: User?
    @State private var isAddressOpen = Demo.shows("ai-address") || Demo.shows("ai-change")

    var body: some View {
        Page {
            LargeTitle(.homeNodeAi)
            if let users { if users.isEmpty { none } else { list(users) } }
            SectionTitle(.settingsConnection)
            Card(inset: 16) {
                connection
                Button { isAddressOpen = true } label: { Row(nil, .aiKeyAddress, detail: .aiKeyToo, end: .screen) }
            }
        }
        .buttonStyle(.row)
        .sheet(item: $shown) { UserSheet(model: model, user: $0, seeHistory: seeHistory) }
        .sheet(isPresented: $isAddressOpen) { AddressSheet(model: model) }
        .task(id: users) { if let name = Demo.user { shown = users?.first { $0.name == name } } }
    }

    private var none: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(.aiNone).type(.body).foregroundStyle(.ink2)
            Button { open(.add) } label: { Text(.homeFinishGo) }.buttonStyle(.primary)
        }
        .padding(EdgeInsets(top: 6, leading: 4, bottom: 8, trailing: 4))
    }

    @ViewBuilder private func list(_ users: [User]) -> some View {
        SectionTitle(.aiCan)
        Card(inset: 16) {
            ForEach(users) { user in
                Button { shown = user } label: { Row(title: user.name, isStrong: true, value: user.lastUsed.ago, end: .screen) {} }
            }
            Button { open(.add) } label: { Row(nil, .aiAddMore, end: .add) }
        }
        // It talks to ChatGPT only.
        if users.contains(where: { $0.name == Assistant.chatGPT.rawValue }) {
            Card { Button { open(.talk) } label: { Row("waveform", .homeTalk, isStrong: true, detail: .homeTalkBody, end: .screen) } }
        }
    }

    // MARK: the connection

    private var connection: some View {
        // The switch says whether it is on. More is said only while it connects.
        let mcp = model.mcp, isConnecting = mcp.mark == .busy
        return VStack(alignment: .leading, spacing: 0) {
            Toggle(isOn: Binding { model.isOpen } set: { model.setOpen($0) }) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(.mcpAllow).type(.bodyMedium).foregroundStyle(.ink)
                    if isConnecting { Text(mcp.title).type(.detailMedium).foregroundStyle(.ink2) }
                    if isConnecting || !model.isOpen, let detail = mcp.detail { Text(detail).type(.detail).foregroundStyle(.ink2) }
                }
            }
            .tint(.liveFill)
            if mcp.fix == .connectAgain, model.isStuck {
                Button { Task { await model.connectAgain() } } label: { Text(.mcpAgain) }.buttonStyle(.small).padding(.top, 10)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 13).frame(minHeight: 54)
    }
}

/// One AI, and the one way to keep it out.
private struct UserSheet: View {
    let model: AppModel
    let user: User
    let seeHistory: () -> Void
    @State private var isAsking = Demo.shows("ai-leave")
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SheetPage(title: user.name) {
            Card(inset: 16) {
                Fact(.aiLastUsed, user.lastUsed.ago)
            }
            Text(.aiKeyCut).type(.detail).foregroundStyle(.ink2)
            Button {
                dismiss()
                seeHistory()
            } label: { Label { Text(.aiHistory) } icon: { Image(systemName: "clock.arrow.circlepath") } }.buttonStyle(.secondary)
            Button { isAsking = true } label: { Text(.settingsChangeAddress) }.buttonStyle(.plainBad)
        }
        .modifier(ChangeAddress(model: model, isAsking: $isAsking) { dismiss() })
        .sensoryFeedback(.warning, trigger: isAsking) { $1 }
    }
}

/// The address that lets an AI in.
private struct AddressSheet: View {
    let model: AppModel
    @State private var isCopied = Demo.shows("ai-address-copied")
    @State private var isAsking = Demo.shows("ai-change")

    var body: some View {
        let address = model.secrets.address
        SheetPage(.aiKeyAddress) {
            // To look at only, with most of the key cut out.
            Text(verbatim: "\(address.prefix(through: address.lastIndex(of: "/") ?? address.startIndex).trimmingPrefix("https://"))…\(address.suffix(4))")
                .type(.code).foregroundStyle(.ink).frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14).padding(.vertical, 11).background(.raised, in: .rect(cornerRadius: Layout.inner))
            Text(.keyHow).type(.body).foregroundStyle(.ink2)
            Note(.wait, "exclamationmark.circle", .keyWarn)
            Button {
                UIPasteboard.general.copySecret(address)
                isCopied = true
            } label: { Label { Text(isCopied ? .commonCopied : .homeAddressCopyIos) } icon: { Image(systemName: isCopied ? "checkmark" : "doc.on.doc") } }
                .buttonStyle(.primary)
            ShareLink(item: address) { Label { Text(.homeAddressShareIos) } icon: { Image(systemName: "square.and.arrow.up") } }.buttonStyle(.secondary)
            Button { isAsking = true } label: { Text(.settingsChangeAddress) }.buttonStyle(.plainBad)
        }
        .modifier(ChangeAddress(model: model, isAsking: $isAsking) {})
        .sensoryFeedback(.success, trigger: isCopied) { $1 }
        .sensoryFeedback(.warning, trigger: isAsking) { $1 }
        .task(id: isCopied) {
            guard isCopied, !Demo.isOn, (try? await Task.sleep(for: .seconds(3))) != nil else { return }
            isCopied = false
        }
    }
}

/// Asks first: every AI that has the address needs the new one.
private struct ChangeAddress: ViewModifier {
    let model: AppModel
    @Binding var isAsking: Bool
    let done: () -> Void

    func body(content: Content) -> some View {
        content.alert(Text(.settingsChangeAddressAsk), isPresented: $isAsking) {
            Button(role: .destructive) { Task { await model.changeAddress(); done() } } label: { Text(.settingsChangeAddress) }
            Button(role: .cancel) {} label: { Text(.commonCancel) }
        } message: { Text(.settingsChangeAddressBody) }
    }
}
