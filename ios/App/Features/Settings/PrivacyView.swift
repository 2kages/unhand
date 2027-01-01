import SwiftUI

struct PrivacyView: View {
    let keep: Keep, hasPasscode: Bool

    var body: some View {
        Page {
            Intro(title: say(.settingsPrivacy))
            Card {
                Row("bubble.left.and.text.bubble.right", .settingsPrivacyScreenIos(host: Shared.relayHost))
                Row("iphone", .privacyHistory(keep: say(keep.name)))
                Row("globe", .privacyCountry)
                if hasPasscode { Row("lock.open", .privacyPasscode) }
                Row("lock", .settingsPrivacyRelayIos)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}
