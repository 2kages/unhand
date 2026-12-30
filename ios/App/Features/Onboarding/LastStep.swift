import SwiftUI

/// All is ready, and what to know from now on.
struct LastStep: View {
    let flow: SetupFlow

    var body: some View {
        StepPage(flow: flow) {
            BigNode(mark: .live)
            Intro(title: .obDoneTitle, text: .obDoneBody)
            Card {
                Row("square.grid.2x2", .obDoneKeepIos)
                Row("switch.2", .obDoneStop)
                Row("arrow.triangle.2.circlepath", .obDoneRestartIos)
            }
        } dock: {
            Button { flow.go(.done) } label: { Text(.obDoneHome) }.buttonStyle(.primary)
        }
    }
}
