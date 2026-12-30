import SwiftUI
import UniformTypeIdentifiers

/// How to add the address to one AI: that AI's page, or the command for one in a terminal.
struct AddPage: View {
    let assistant: Assistant
    let address: String
    /// It is added. Nil: opened from Home, where nothing follows.
    var added: (() -> Void)?
    /// The owner has the address or the command now.
    @State private var isGiven = Demo.shows("ob-connect-chatgpt-copied")
    @State private var isCopied = false

    var body: some View {
        StagePage(title: assistant.command == nil ? assistant.addTitle : .guideCommandTitle, text: .guideSecret,
                  question: .init(assistant.command == nil ? .guideHelp : .guideMore, assistant.note)) {
            art
        } dock: {
            if isGiven, let added {
                Button(action: added) { Text(.obConnectAdded) }.buttonStyle(.primary)
                Button(action: first) { Text(isCopied && !isSharedFirst ? .commonCopied : firstTitle) }.buttonStyle(.plainInk)
            } else {
                Button(action: first) { Text(isCopied && !isSharedFirst ? .commonCopied : firstTitle) }.buttonStyle(.primary)
                Button(action: second) { Text(isCopied && isSharedFirst ? .commonCopied : isSharedFirst ? .guideCommandCopy : .guideComputer) }.buttonStyle(.plainInk)
            }
        }
        .task(id: isCopied) {
            try? await Task.sleep(for: .seconds(3))
            isCopied = false
        }
        .sensoryFeedback(.success, trigger: isCopied) { $1 }
    }

    // MARK: the two buttons

    /// A command is for a computer, so it is sent there first, and copied second.
    private var isSharedFirst: Bool { assistant.command != nil }

    private var firstTitle: LocalizedStringResource { isSharedFirst ? .guideCommandSend : assistant.page == nil ? .homeAddressCopy : .guideGo(ai: assistant.name) }

    private func first() {
        if isSharedFirst { return share() }
        copy()
        if let page = assistant.pageInBrowser { UIApplication.shared.open(page) }
    }

    private func second() { if isSharedFirst { copy() } else { share() } }

    private var secret: String { assistant.command?(address) ?? address }

    private func copy() {
        UIPasteboard.general.copySecret(secret)
        (isCopied, isGiven) = (true, true)
    }

    /// With the page to open there.
    private func share() {
        ShareSheet.show([assistant.page?.absoluteString, secret].compactMap(\.self).joined(separator: "\n"))
        isGiven = true
    }

    // MARK: what the owner will see

    @ViewBuilder private var art: some View {
        if assistant.command != nil { Command(text: shown).modifier(StagePanel()) } else { Screenshot(.guideAt) }
    }

    /// To look at only, with the middle of the address cut out.
    private var shown: String {
        let short = "\(address.prefix(through: address.lastIndex(of: "/") ?? address.startIndex))…\(address.suffix(4))"
        return assistant.command?(short.replacing("/", with: "/\u{2060}")) ?? "" // no new line after a slash, or the address falls apart
    }
}

private struct Command: View {
    let text: String
    @Environment(\.zoom) private var zoom

    var body: some View {
        Text(verbatim: text).type(.code, zoom: zoom).foregroundStyle(.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16 * zoom).padding(.vertical, 14 * zoom).background(.surface, in: .rect(cornerRadius: Layout.inner))
    }
}

extension UIPasteboard {
    /// Whoever has the address can use the phone, so it doesn't stay in the clipboard.
    func copySecret(_ text: String) {
        setItems([[UTType.utf8PlainText.identifier: text]], options: [.expirationDate: Date.now + 600])
    }
}

/// `ShareLink` doesn't tell that it was tapped, and the page has to know.
@MainActor private enum ShareSheet {
    static func show(_ text: String) {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
        var top = scene?.keyWindow?.rootViewController
        while let next = top?.presentedViewController { top = next }
        top?.present(UIActivityViewController(activityItems: [text], applicationActivities: nil), animated: true)
    }
}
