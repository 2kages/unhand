import SwiftUI
import UniformTypeIdentifiers

/// What the owner gives to an AI. Whoever has it can use the phone, and that stands right below it.
struct AddressView: View {
    let address: String
    /// The one to give it to, if it is known. Its page opens as well, or there is a command to copy.
    var assistant: Assistant?
    @State private var isCopied = Demo.shows("home-copied")
    @Environment(\.openURL) private var openURL
    private var command: ((_ address: String) -> String)? { assistant?.command }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: shown).type(.code).foregroundStyle(.ink)
                .lineLimit(command == nil ? 1 : nil).truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14).padding(.vertical, 11)
                .background(.raised, in: .rect(cornerRadius: Layout.inner))
            HStack(spacing: 8) {
                Button(action: copy) {
                    Label { Text(isCopied ? .commonCopied : label) } icon: { Image(systemName: isCopied ? "checkmark" : assistant?.page == nil ? "doc.on.doc" : "arrow.up.right") }
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.small)
                ShareLink(item: secret) {
                    Image(systemName: "square.and.arrow.up").font(.system(size: 16, weight: .medium)).foregroundStyle(.ink)
                        .frame(width: 40, height: 40).background(.raised, in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(command == nil ? .homeAddressShare : .commonShare))
            }
            Text(command == nil ? .homeAddressWarn : .guideCommandWarn).type(.detail).foregroundStyle(.ink3).padding(.top, 2)
        }
        .sensoryFeedback(.success, trigger: isCopied) { $1 }
        .task(id: isCopied) {
            guard isCopied, !Demo.isOn else { return }
            try? await Task.sleep(for: .seconds(3))
            isCopied = false
        }
    }

    private var label: LocalizedStringResource {
        guard let assistant else { return .homeAddressCopy }
        return assistant.command != nil ? .guideCommandCopy : assistant.page != nil ? .guideGo(ai: assistant.name) : .homeAddressCopy
    }

    private var secret: String { command?(address) ?? address }
    /// To look at only, with the middle of the address cut out.
    private var shown: String {
        guard let command else { return String(address.trimmingPrefix("https://")) }
        let short = "\(address.prefix(through: address.lastIndex(of: "/") ?? address.startIndex))…\(address.suffix(8))"
        return command(short.replacing("/", with: "/\u{2060}")) // no new line after a slash, or the address falls apart
    }

    private func copy() {
        // It doesn't stay in the clipboard.
        UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: secret]], options: [.expirationDate: Date.now + 600])
        isCopied = true
        if let page = assistant?.page { openURL(page.url) }
    }
}
