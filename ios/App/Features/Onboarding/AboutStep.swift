import SwiftUI

/// What it does, and what keeps the owner in control.
struct AboutStep: View {
    let flow: SetupFlow

    var body: some View {
        StepPage(flow: flow, back: .welcome) {
            Intro(title: .obDoesTitle, text: .obDoesBody)
            Card(inset: 16) {
                Row(nil, .obDoesAsk1, isStrong: true)
                Row(nil, .obDoesAsk2, isStrong: true)
                Row(nil, .obDoesAsk3, isStrong: true)
            }
            SectionTitle(.obDoesControlTitle)
            Card {
                Row("switch.2", .obDoesStop)
                Row("lock", .obDoesPassword)
                Row("clock.arrow.circlepath", .obDoesHistory)
            }
            Footer(.obDoesPrivacy(host: Shared.relayHost))
        } dock: {
            Button { flow.next() } label: { Text(.commonContinue) }.buttonStyle(.primary)
        }
    }
}
