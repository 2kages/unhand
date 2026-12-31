import SwiftUI

/// iOS's question about the VPN, before it comes.
struct VpnStep: View {
    let model: AppModel
    let flow: SetupFlow

    var body: some View {
        Group {
            if let problem = model.problem {
                FaultPage(fault: .fault(problem)) { Button { Task { await model.retry() } } label: { Text(.commonRetry) }.buttonStyle(.primary) }
            } else {
                StagePage(title: .obVpnTitle, text: .obVpnBody) { Emblem(symbol: "key") } dock: {
                    Button { flow.isGuide ? flow.next() : model.addVpn() } label: { Text(.obVpnGo) }
                        .buttonStyle(.primary(isBusy: model.isAsking)).disabled(model.isAsking)
                        .help([.init(.obVpnOtherTitle, .obVpnOtherBody), .init(.obVpnWarnsTitle, .obVpnWarnsBody)])
                }
            }
        }
        .stepBar(flow, back: model.isAsking ? nil : { flow.go(.pair) })
        .sensoryFeedback(.error, trigger: model.problem) { $1 != nil }
    }
}
