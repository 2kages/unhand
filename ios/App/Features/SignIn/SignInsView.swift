import SwiftUI

/// The address for AIs that sign in, and those that did. The owner takes one's access away here.
struct SignInsView: View {
    let model: AppModel
    @State private var leaving: Status.Grant?

    var body: some View {
        Page {
            SectionTitle(.signinAddressTitle)
            AddressView(address: model.secrets.signInAddress, note: .signinAddressBody)
                .padding(Layout.cardPadding)
                .modifier(CardSurface())
            // Only the tunnel knows them.
            if let grants = model.status?.grants {
                SectionTitle(.signinListTitle)
                if grants.isEmpty {
                    Footer(.signinListNone)
                } else {
                    Card(inset: 16) {
                        ForEach(grants) { grant in
                            Button { leaving = grant } label: { Row(title: grant.name, detail: detail(grant), end: .remove) {} }
                        }
                    }
                }
            }
        }
        .buttonStyle(.row)
        .pageTitle(.settingsSignIns)
        .alert(Text(.signinRemoveAsk(ai: leaving?.name ?? "")), isPresented: Binding { leaving != nil } set: { if !$0 { leaving = nil } }, presenting: leaving) { grant in
            Button(role: .destructive) { Task { await model.remove(grant) } } label: { Text(.signinRemove) }
            Button(role: .cancel) {} label: { Text(.commonCancel) }
        } message: { _ in Text(.signinRemoveBody) }
        .sensoryFeedback(.warning, trigger: leaving) { $1 != nil }
    }

    private func detail(_ grant: Status.Grant) -> String {
        let host = grant.host == "localhost" ? String(localized: .signinListLocal) : grant.host
        let date = Date(timeIntervalSince1970: grant.since).formatted(date: .abbreviated, time: .omitted)
        return String(localized: .signinListSince(host: host, date: date))
    }
}
