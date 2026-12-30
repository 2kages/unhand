import SwiftUI
import UniformTypeIdentifiers

/// What the owner gives to an AI. Whoever has it can use the phone, and that stands right below it.
struct AddressView: View {
    let address: String
    @State private var isCopied = Demo.shows("home-copied")

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: String(address.trimmingPrefix("https://"))).type(.code).foregroundStyle(.ink)
                .lineLimit(1).truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14).padding(.vertical, 11)
                .background(.raised, in: .rect(cornerRadius: Layout.inner))
            HStack(spacing: 8) {
                Button(action: copy) {
                    Label { Text(isCopied ? .commonCopied : .homeAddressCopy) } icon: { Image(systemName: isCopied ? "checkmark" : "doc.on.doc") }
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.small)
                ShareLink(item: address) {
                    Image(systemName: "square.and.arrow.up").font(.system(size: 16, weight: .medium)).foregroundStyle(.ink)
                        .frame(width: 40, height: 40).background(.raised, in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(.homeAddressShare))
            }
            Text(.homeAddressWarn).type(.detail).foregroundStyle(.ink3).padding(.top, 2)
        }
        .sensoryFeedback(.success, trigger: isCopied) { $1 }
        .task(id: isCopied) {
            guard isCopied, !Demo.isOn else { return }
            try? await Task.sleep(for: .seconds(3))
            isCopied = false
        }
    }

    private func copy() {
        // It doesn't stay in the clipboard.
        UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: address]], options: [.expirationDate: Date.now + 600])
        isCopied = true
    }
}

struct AddressCard: View {
    let address: String
    var body: some View { Card { AddressView(address: address).padding(.horizontal, 16).padding(.vertical, 18) } }
}
