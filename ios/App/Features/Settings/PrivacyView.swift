import SwiftUI

struct PrivacyView: View {
    let keep: Keep

    var body: some View {
        Page {
            Card {
                Row("bubble.left.and.text.bubble.right", .settingsPrivacyScreen(host: Shared.relayHost))
                Row("iphone", .privacyHistory(keep: say(keep.name)))
                Row("lock", .settingsPrivacyRelay)
            }
        }
        .pageTitle(.settingsPrivacy)
    }
}
