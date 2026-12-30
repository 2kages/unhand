import SwiftUI

/// How to start ChatGPT Voice without touching the phone.
struct VoiceView: View {
    var body: some View {
        Page {
            Intro(title: .voiceTitle, text: .voiceBody, style: .title)
            VoiceWays()
        }
        .pageTitle(.settingsVoice)
    }
}

struct VoiceWays: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        Card {
            way("person.wave.2", .voiceSiri, .voiceSiriBody, cost: .voiceSiriCost, isFree: true) {
                Text(.voiceSiriSay).type(.bodyMedium).padding(.vertical, 4)
            }
            way("iphone.radiowaves.left.and.right", .voiceBack, .voiceBackBody, cost: .voiceBackCost) {}
            way("mic", .voiceVocal, .voiceVocalBody, cost: .voiceVocalCost) {}
        }
        Footer(.voiceMeasured)
        Note(kind: .neutral, icon: "plus.circle", title: .voiceShortcut, text: String(localized: .voiceShortcutBody)) {
            Button { openURL(URL(string: "shortcuts://")!) } label: { Text(.voiceShortcutOpen) }.buttonStyle(.onNote).padding(.top, 10)
        }
        SectionTitle(.voiceNeeds)
        Card {
            Row("iphone", .voiceNeeds1)
            Row("hand.tap", .voiceNeeds2)
            Row("lock", .voiceNeeds3)
        }
        Footer(.voiceIdle)
    }

    private func way(_ icon: String, _ name: LocalizedStringResource, _ how: LocalizedStringResource, cost: LocalizedStringResource,
                     isFree: Bool = false, @ViewBuilder say: () -> some View) -> some View {
        let words = say()
        return Row(icon: icon, title: String(localized: name), isStrong: true) {
            words
            Text(how).type(.detail).foregroundStyle(.ink2)
            Text(cost).type(.detail).foregroundStyle(isFree ? .live : .wait).padding(.top, 4)
        }
    }
}
