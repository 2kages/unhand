import SwiftUI

/// Everything that has to be done before an AI can use this phone, one step after the other.
struct SetupView: View {
    let model: AppModel
    /// Opened again from Settings: it has its own place, and can be closed.
    var isGuide = false
    @State private var own = Setup.welcome
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            // Welcome stays while iOS asks its first question over it.
            step.id(flow.step == .local ? .welcome : flow.step).transition(.opacity)
        }
        .animation(Motion.change, value: flow.step)
    }

    @ViewBuilder private var step: some View {
        switch flow.step {
        case .welcome, .local: WelcomeStep(model: model, flow: flow)
        case .developer: DeveloperStep(model: model, flow: flow)
        case .pair: PairStep(model: model, flow: flow)
        case .vpn, .start:
            // Until the VPN is on, whatever goes wrong is about the VPN.
            let isVpn = flow.step == .vpn || model.isAsking || (model.status == nil && model.isVpnNew) || ["vpn", "vpn-refused"].contains(model.problem)
            if isVpn { VpnStep(model: model, flow: flow) } else { ReadyStep(model: model, flow: flow) }
        case .add: AddPage(model: model, flow: flow) { flow.next() }
        case .try: TryStep(model: model, flow: flow)
        case .away: AwayStep(model: model, flow: flow)
        case .done: EmptyView()
        }
    }

    private var flow: SetupFlow {
        let step = isGuide ? own : model.setup
        var flow = SetupFlow(step: step, go: go) {
            await model.offer { go(after(.pair)) }
        } next: {
            go(after(step))
        } later: {
            model.setUpLater()
        } close: {
            model.cancelPairing()
            dismiss()
        }
        flow.isGuide = isGuide
        return flow
    }

    private func go(_ step: Setup) {
        if !isGuide { model.reach(step) } else if step == .done { dismiss() } else { own = step }
    }

    /// The next step that has something to do on this phone.
    private func after(_ step: Setup) -> Setup {
        let next = step.next
        // The guide never turns on what the owner has switched off.
        let isOff = isGuide && (model.step == .paused && [.vpn, .start].contains(next) || !model.isOpen && next == .start)
        return model.isNeedless(next) || isOff ? after(next) : next
    }
}

/// Where the owner is, and where they can go from there.
struct SetupFlow {
    let step: Setup
    let go: (Setup) -> Void
    /// Offers this app to Settings; once it is paired there, the setup goes on. The answer: whether Settings shows it now.
    let offer: () async -> Bool
    let next: () -> Void
    /// Home, for now.
    let later: () -> Void
    let close: () -> Void
    var isGuide = false
    /// One step only, so there is no line of steps.
    var isAlone = false
}
