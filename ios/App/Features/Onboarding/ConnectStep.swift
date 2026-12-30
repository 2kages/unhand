import SwiftUI

/// Gives the address to an AI.
struct ConnectStep: View {
    let model: AppModel
    let flow: SetupFlow

    var body: some View {
        StepPage(flow: flow, back: .start, later: flow.later) {
            Intro(title: .obConnectTitle, text: .obConnectBody)
            AddressCard(address: model.secrets.address)
            Note(.neutral, "laptopcomputer.and.iphone", .obConnectComputer)
            GuideSteps()
        } dock: {
            Button { flow.next() } label: { Text(.obConnectAdded) }.buttonStyle(.primary)
        }
    }
}
