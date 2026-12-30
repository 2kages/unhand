import SwiftUI

/// Asks which AI gets the address.
struct ConnectStep: View {
    let model: AppModel
    let flow: SetupFlow
    @State private var isPrivacyOpen = false

    var body: some View {
        Page {
            Intro(title: .obConnectTitle)
            AssistantList {
                model.choose($0)
                flow.next()
            } seePrivacy: { isPrivacyOpen = true }
        }
        .stepBar(flow, back: { flow.go(.start) }, later: flow.later)
        .navigationDestination(isPresented: $isPrivacyOpen) { PrivacyView() }
    }
}

/// Gives the address to that one.
struct AddStep: View {
    let model: AppModel
    let flow: SetupFlow
    /// How many had connected when this page came. An earlier one doesn't count: an AI says hello again whenever it connects anew.
    @State private var hellos: Int?

    var body: some View {
        AddPage(assistant: model.assistant, address: model.secrets.address) { flow.next() }
            .stepBar(flow, back: { flow.go(.connect) }, later: flow.later)
            .onChange(of: model.status?.hellos, initial: true) { _, now in
                guard let now else { return }
                if let hellos, now > hellos { return flow.next() }
                hellos = now // the first count, or a new tunnel that starts at 0
            }
    }
}
