import SwiftUI

/// The first start and the test, on one page with nothing to tap: the VPN, the phone's own control service, Apple's package if it is
/// missing, and then the app has the button on this page pressed by way of its address.
struct ReadyStep: View {
    let model: AppModel
    let flow: SetupFlow
    @State private var test: SelfTest
    /// Of the test. Nil: the phone can't be controlled yet.
    @State private var round: Int?
    /// It stays, even if the relay is gone for a moment after it.
    @State private var isDone = false

    init(model: AppModel, flow: SetupFlow) {
        (self.model, self.flow) = (model, flow)
        _test = State(initialValue: SelfTest(model))
    }

    var body: some View {
        let trouble = isDone ? nil : trouble
        StagePage(trouble: trouble, title: isDone ? .obStartReadyIos : trouble == nil ? .obStartTitle : .testFailed,
                  text: isDone ? .obStartReadyBody : nil, waiting: isDone || trouble != nil ? nil : leg) {
            // A real button, not a drawing: the test finds it the way VoiceOver does.
            TestTarget(test: test, isLarge: true).modifier(StagePanel())
        } dock: {
            if isDone {
                Button { flow.next() } label: { Text(.commonContinue) }.buttonStyle(.primary)
            } else if trouble != nil {
                switch round == nil ? model.control.fix : .retry {
                case .retry: Button(action: retry) { Text(.commonRetry) }.buttonStyle(.primary)
                case .pairAgain: Button { flow.go(.pair) } label: { Text(.settingsPairAgain) }.buttonStyle(.primary)
                case nil: EmptyView() // it goes on by itself
                }
            }
        }
        .stepBar(flow, later: flow.later)
        .onChange(of: model.control.mark == .live, initial: true) { _, isReady in if isReady, round == nil { round = 0 } }
        .onChange(of: test.hasPassed) { if $1 { isDone = true } }
        .task(id: round) { if round != nil { await test.run() } }
        .sensoryFeedback(trigger: trouble != nil) { $1 ? .error : nil }
        .sensoryFeedback(.success, trigger: isDone) { $1 }
    }

    private func retry() {
        if let round { self.round = round + 1 } else { Task { await model.retry() } }
    }

    /// What goes on now.
    private var leg: LocalizedStringResource {
        if round != nil { return .obStartTest }
        if model.isLoadingImage { return .obStartImage }
        return model.status == nil ? .obStartVpn : .obStartPhone
    }

    private var trouble: Trouble? {
        if round != nil { return test.broken.map { .init(text: $0.why ?? "", title: $0.title) } }
        let control = model.control
        guard control.mark == .fail || control.mark == .wait else { return nil }
        let isWait = control.mark == .wait
        return .init(text: control.detail ?? "", title: control.fix == nil ? control.title : nil, isWait: isWait, icon: isWait ? "info.circle" : "exclamationmark.circle")
    }
}
