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
        let fault = isDone ? nil : fault
        Group {
            if let fault {
                FaultPage(fault: fault, waiting: fault.symbol == "wifi" ? .obWifiWait : nil) {
                    switch fault.fix {
                    case .retry: Button(action: retry) { Text(.commonRetry) }.buttonStyle(.primary)
                    case .pairAgain: Button { flow.go(.pair) } label: { Text(.settingsPairAgain) }.buttonStyle(.primary)
                    case .addShortcut: Button(action: model.addShortcut) { Text(.reconnectAdd) }.buttonStyle(.primary)
                    case .reconnect: Button { model.reconnect() } label: { Text(.reconnectGo) }.buttonStyle(.primary)
                    default: EmptyView() // it goes on by itself
                    }
                }
            } else if !isDone, model.isInAirplaneMode {
                StagePage(title: .controlAirplaneIos, text: .controlAirplaneBody, waiting: .mcpWaitNetwork) { BigMark() } dock: {}
            } else {
                StagePage(title: isDone ? .obStartReadyIos : .obStartTitle, waiting: isDone ? nil : leg) {
                    // A real button, not a drawing: the test finds it the way VoiceOver does.
                    LargeTestTarget(test: test).modifier(StagePanel())
                } dock: {}
            }
        }
        .stepBar(flow, later: isDone ? nil : flow.later)
        // The test needs the relay, and so a network.
        .onChange(of: model.control.mark == .live && model.status?.network != "none", initial: true) { _, isReady in if isReady, round == nil { round = 0 } }
        // Without Wi-Fi it can't go on, and starts over by itself once there is some.
        .onChange(of: isWaitingForWifi) { if $1, !isDone { round = nil } }
        .onChange(of: test.hasPassed) { if $1 { isDone = true } }
        // Nothing to decide here, so it goes on by itself.
        .task(id: isDone) {
            guard isDone, !Demo.stays else { return }
            AccessibilityNotification.Announcement(say(.obStartReadyIos)).post()
            guard (try? await Task.sleep(for: .seconds(1.8))) != nil else { return }
            flow.next()
        }
        .task(id: round) { if round != nil { await test.run() } }
        .sensoryFeedback(trigger: fault != nil) { $1 ? .error : nil }
        .sensoryFeedback(.success, trigger: isDone) { $1 }
    }

    private func retry() {
        if let round { self.round = round + 1 } else { Task { await model.retry() } }
    }

    /// What goes on now.
    private var leg: LocalizedStringResource {
        if round != nil { return .obStartTestIos }
        if model.isLoadingImage { return .obStartImage }
        if model.status?.phone == "ready" { return .mcpWaitNetwork }
        return model.status == nil ? .obStartVpn : .obStartPhone
    }

    private var isWaitingForWifi: Bool { model.control.symbol == "wifi" }

    private var fault: Condition? {
        if round != nil, !isWaitingForWifi { return test.fault }
        let control = model.control
        return control.mark == .fail || control.mark == .wait ? control : nil
    }
}
