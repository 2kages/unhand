import SwiftUI

/// Asks which AI gets the address.
struct ConnectStep: View {
    let model: AppModel
    let flow: SetupFlow

    var body: some View {
        StepPage(flow: flow, back: .test, later: flow.later) {
            Intro(title: .obConnectTitle, text: .obConnectBody)
            AssistantList {
                model.choose($0)
                flow.next()
            }
        } dock: {}
    }
}

/// Gives the address to that one.
struct AddStep: View {
    let model: AppModel
    let flow: SetupFlow

    var body: some View {
        StepPage(flow: flow, back: .connect, later: flow.later) {
            Intro(title: model.assistant.addTitle)
            AddSteps(assistant: model.assistant, address: model.secrets.address)
        } dock: {
            Button { flow.next() } label: { Text(.obConnectAdded) }.buttonStyle(.primary)
        }
    }
}
