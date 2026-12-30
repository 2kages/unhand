import SwiftUI

struct TestStep: View {
    let flow: SetupFlow
    @State private var test: SelfTest
    @State private var round = 0

    init(model: AppModel, flow: SetupFlow) {
        self.flow = flow
        _test = State(initialValue: SelfTest(model))
    }

    var body: some View {
        StepPage(flow: flow, back: .connect, later: flow.later) {
            Intro(title: test.isRunning ? .obTestTitle : test.hasPassed ? .testPassed : .testFailed)
            TestPanel(test: test, round: round)
        } dock: {
            if test.hasPassed {
                Button { flow.next() } label: { Text(.commonContinue) }.buttonStyle(.primary)
            } else {
                Button { round += 1 } label: { Text(test.isRunning ? .testRunning : .commonRetry) }
                    .buttonStyle(.primary(isBusy: test.isRunning)).disabled(test.isRunning)
            }
        }
    }
}
