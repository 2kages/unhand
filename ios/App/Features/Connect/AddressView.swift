import SwiftUI

/// What the owner gives to an AI. Whoever has it can use the phone, and that stands right below it. `note`: for an address
/// that is another kind.
struct AddressView: View {
    let address: String
    var note = LocalizedStringResource.homeAddressWarn
    @State private var isCopied = Demo.shows("home-copied")

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: String(address.trimmingPrefix("https://"))).type(.code).foregroundStyle(.ink)
                .lineLimit(1).truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14).padding(.vertical, 11)
                .background(.raised, in: .rect(cornerRadius: Layout.inner))
            HStack(spacing: 8) {
                Button {
                    UIPasteboard.general.copySecret(address)
                    isCopied = true
                } label: {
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
            Text(note).type(.detail).foregroundStyle(.ink3).padding(.top, 2)
        }
        .sensoryFeedback(.success, trigger: isCopied) { $1 }
        .task(id: isCopied) {
            guard isCopied, !Demo.isOn else { return }
            try? await Task.sleep(for: .seconds(3))
            isCopied = false
        }
    }
}
