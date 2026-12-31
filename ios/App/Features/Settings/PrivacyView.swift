import SwiftUI

struct PrivacyView: View {
    let keep: Keep

    var body: some View {
        Page {
            Intro(title: say(.settingsPrivacy))
            Card {
                Row("bubble.left.and.text.bubble.right", .settingsPrivacyScreenIos(host: Shared.relayHost))
                Row("iphone", .privacyHistory(keep: say(keep.name)))
                Row("lock", .settingsPrivacyRelayIos)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}
