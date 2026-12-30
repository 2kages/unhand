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
                Button { isAddressOpen = true } label: { Row("key", .aiKeyAddress, end: .screen) }
            }
        }
        .buttonStyle(.row)
        .sheet(item: $shown) { UserSheet(model: model, user: $0, seeHistory: seeHistory) }
        .sheet(isPresented: $isAddressOpen) { KeyAddressSheet(model: model) }
        .task(id: users) { if let name = Demo.user { shown = users?.first { $0.name == name } } }
    }

    private var none: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(.aiNone).type(.body).foregroundStyle(.ink2)
            Button { open(.add) } label: { Text(.homeGuide) }.buttonStyle(.primary)
        }
        .padding(EdgeInsets(top: 6, leading: 4, bottom: 8, trailing: 4))
    }

    @ViewBuilder private func list(_ users: [User]) -> some View {
        SectionTitle(.aiCan)
        Card(inset: 16) {
            ForEach(users) { user in
                Button { shown = user } label: { Row(title: user.name, isStrong: true, value: user.lastUsed?.ago, end: .screen) {} }
            }
            Button { open(.add) } label: { Row("plus.circle", .aiAddMore, end: .screen) }
        }
        // It talks to ChatGPT only.
        if users.contains(where: { $0.name == Assistant.chatGPT.rawValue }) {
            Card { Button { open(.talk) } label: { Row("waveform", .homeTalk, isStrong: true, detail: .homeTalkBody, end: .screen) } }
        }
    }

    // MARK: the connection

    private var connection: some View {
        // While the phone can't be controlled, that is what is in the way.
        let isWaiting = model.isOpen && model.control.mark != .live
        let mark = isWaiting ? .off : model.mcp.mark, title = isWaiting ? model.control.title : model.mcp.title
        return VStack(alignment: .leading, spacing: 0) {
            Toggle(isOn: Binding { model.isOpen } set: { model.setOpen($0) }) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(.homeMcp).type(.bodyMedium).foregroundStyle(.ink)
                    Text(title).type(.detailMedium).foregroundStyle(mark.color)
                    if !isWaiting, let detail = model.mcp.detail { Text(detail).type(.detail).foregroundStyle(.ink2) }
                }
            }
            .tint(.liveFill)
            if model.mcp.fix == .connectAgain {
                Button { Task { await model.connectAgain() } } label: { Text(.mcpAgain) }.buttonStyle(.small).padding(.top, 10)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 13)
    }
}

/// One AI: how it gets in, and the one way to take that away.
private struct UserSheet: View {
    let model: AppModel
    let user: User
    let seeHistory: () -> Void
    @State private var isAsking = Demo.shows("ai-leave")
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SheetPage(title: user.name) {
            Card(inset: 16) {
                if let grant = user.grant {
                    Fact(.aiGoes, grant.host == "localhost" ? say(.signinListLocal) : grant.host)
                    Fact(.aiSince, Date(timeIntervalSince1970: grant.since).said(date: .abbreviated, time: .omitted))
                } else {
                    Fact(.aiHow, say(.aiKeyAddress))
                }
                if let used = user.lastUsed { Fact(.aiLastUsed, used.ago) }
            }
            if user.grant == nil { Text(.aiKeyCut).type(.detail).foregroundStyle(.ink2) }
            if user.lastUsed != nil {
                Button {
                    dismiss()
                    seeHistory()
                } label: { Label { Text(.aiHistory) } icon: { Image(systemName: "clock.arrow.circlepath") } }.buttonStyle(.secondary)
            }
            Button { isAsking = true } label: { Text(user.grant == nil ? .settingsChangeAddress : .signinRemove) }.buttonStyle(.plainBad)
        }
        .modifier(ChangeAddress(model: model, isAsking: user.grant == nil ? $isAsking : .constant(false)) { dismiss() })
        .alert(Text(.signinRemoveAsk(ai: user.name)), isPresented: user.grant == nil ? .constant(false) : $isAsking, presenting: user.grant) { grant in
            Button(role: .destructive) { Task { await model.remove(grant); dismiss() } } label: { Text(.signinRemove) }
            Button(role: .cancel) {} label: { Text(.commonCancel) }
        } message: { _ in Text(.signinRemoveBody) }
        .sensoryFeedback(.warning, trigger: isAsking) { $1 }
    }
}

/// The address that lets in without a question. `adding`: opened while adding this AI, which can't sign in.
struct KeyAddressSheet: View {
    let model: AppModel
    var adding: Assistant?
    var copied: () -> Void = {}
    @State private var isCopied = Demo.shows("ai-address-copied")
    @State private var isAsking = Demo.shows("ai-change")
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let address = model.secrets.address, command = adding?.command
        // To look at only, with most of the key cut out.
        let short = "\(address.prefix(through: address.lastIndex(of: "/") ?? address.startIndex))…\(address.suffix(4))"
        SheetPage(.aiKeyAddress) {
            Text(verbatim: command?(short) ?? String(short.trimmingPrefix("https://"))).type(.code).foregroundStyle(.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14).padding(.vertical, 11).background(.raised, in: .rect(cornerRadius: Layout.inner))
            (adding == nil ? Text("\(Text(.homeAddressWarn)) \(Text(.keyNoAsk))") : command == nil ? Text("\(Text(.keyHow)) \(Text(.homeAddressWarn))") : Text(.homeAddressWarn))
                .type(.detail).foregroundStyle(.ink2)
            Button {
                UIPasteboard.general.copySecret(command?(address) ?? address)
                isCopied = true
                guard adding != nil else { return }
                copied()
                dismiss()
            } label: {
                Label { Text(isCopied ? .commonCopied : command == nil ? .homeAddressCopy : .guideCommandCopy) } icon: { Image(systemName: isCopied ? "checkmark" : "doc.on.doc") }
            }
            .buttonStyle(.primary)
            if adding == nil {
                ShareLink(item: address) { Label { Text(.homeAddressShare) } icon: { Image(systemName: "square.and.arrow.up") } }.buttonStyle(.secondary)
                Button { isAsking = true } label: { Text(.settingsChangeAddress) }.buttonStyle(.plainBad)
            }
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
