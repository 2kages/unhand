import SwiftUI

/// Says what the VPN is for, before iOS asks about it.
struct VpnStep: View {
    let model: AppModel
    let flow: SetupFlow

    var body: some View {
        StepPage(flow: flow, back: model.isAsking ? nil : .pair) {
            Intro(title: .obVpnTitle, text: .obVpnBody)
            if let problem = model.problem {
                Note(problem: explain(problem))
            } else if model.isJustPaired {
                Note(.live, "checkmark", title: .obPairDoneTitle, .obPairDoneBody)
            }
            DrawnQuestion(question: .obVpnAsk)
            Card {
                Row("arrow.triangle.2.circlepath", .obVpnWhy1)
                Row("square.grid.2x2", .obVpnWhy2)
                Row("switch.2", .obVpnWhy3)
            }
        } dock: {
            if model.problem != nil {
                Button { Task { await model.retry() } } label: { Text(.commonRetry) }.buttonStyle(.primary)
            } else {
                Button { flow.isGuide ? flow.next() : model.addVpn() } label: { Text(.obVpnGo) }
                    .buttonStyle(.primary(isBusy: model.isAsking)).disabled(model.isAsking)
            }
        }
        .sensoryFeedback(.error, trigger: model.problem) { $1 != nil }
    }
}
