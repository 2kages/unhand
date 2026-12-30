import SwiftUI

struct VoiceStep: View {
    let flow: SetupFlow

    var body: some View {
        StepPage(flow: flow, back: .test, later: flow.next) {
            Intro(title: .voiceTitle, text: .voiceBody)
            VoiceWays()
        } dock: {
            Button { flow.next() } label: { Text(.commonContinue) }.buttonStyle(.primary)
        }
    }
}
