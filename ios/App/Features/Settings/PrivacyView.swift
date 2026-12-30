import SwiftUI

struct PrivacyView: View {
    var body: some View {
        Page {
            Card {
                Row("bubble.left.and.text.bubble.right", .settingsPrivacyScreen(host: Shared.relayHost))
                Row("iphone", .settingsPrivacyHistory)
                Row("lock", .settingsPrivacyRelay)
            }
        }
        .pageTitle(.settingsPrivacy)
    }
}
