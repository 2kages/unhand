import SwiftUI

/// iOS's question about the VPN, before it comes.
struct VpnStep: View {
    let model: AppModel
    let flow: SetupFlow

    var body: some View {
        StagePage(trouble: model.problem.map { .init(text: explain($0)) }, title: .obVpnTitle, text: .obVpnBody, question: .init(.obVpnOtherTitle, .obVpnOtherBody)) {
            Screenshot(.obVpnAsk, .obVpnAskBody, .obAskAllow)
        } dock: {
            if model.problem != nil {
                Button { Task { await model.retry() } } label: { Text(.commonRetry) }.buttonStyle(.primary)
            } else {
                Button { flow.isGuide ? flow.next() : model.addVpn() } label: { Text(.obVpnGo) }
                    .buttonStyle(.primary(isBusy: model.isAsking)).disabled(model.isAsking)
            }
        }
        .stepBar(flow, back: model.isAsking ? nil : { flow.go(.pair) })
        .sensoryFeedback(.error, trigger: model.problem) { $1 != nil }
    }
}
