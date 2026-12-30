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
            step.id(flow.step).transition(.opacity)
        }
        .animation(Motion.change, value: flow.step)
    }

    @ViewBuilder private var step: some View {
        switch flow.step {
        case .welcome: WelcomeStep(flow: flow)
        case .about: AboutStep(flow: flow)
        case .check: CheckStep(model: model, flow: flow)
        case .pair: PairStep(model: model, flow: flow)
        case .vpn, .start:
            // Until the VPN is on, whatever goes wrong is about the VPN.
            let isVpn = flow.step == .vpn || model.isAsking || (model.status == nil && model.isVpnNew) || ["vpn", "vpn-refused"].contains(model.problem)
            if isVpn { VpnStep(model: model, flow: flow) } else { StartStep(model: model, flow: flow) }
        case .test: TestStep(model: model, flow: flow)
        case .connect: ConnectStep(model: model, flow: flow)
        case .add: AddStep(model: model, flow: flow)
        case .try: TryStep(model: model, flow: flow)
        case .voice: VoiceStep(flow: flow)
        case .last, .done: LastStep(flow: flow)
        }
    }

    private var flow: SetupFlow {
        SetupFlow(step: isGuide ? own : model.setup, assistant: model.assistant) { step in
            if !isGuide { return model.reach(step) }
            if step == .done { return dismiss() }
            // It never turns on what the owner has switched off.
            let isSkipped = model.step == .paused && [.vpn, .start].contains(step) || !model.canTest && step == .test
            own = isSkipped ? (own < step ? .connect : .pair) : step == .vpn && !model.isVpnNew ? .start : step
        } later: {
            model.setUpLater()
        } close: {
            dismiss()
        }
        .with(isGuide: isGuide)
    }
}

/// Where the owner is, and where they can go from there.
struct SetupFlow {
    let step: Setup
    /// The AI that the owner picked.
    let assistant: Assistant
    let go: (Setup) -> Void
    /// Home, for now.
    let later: () -> Void
    let close: () -> Void
    private(set) var isGuide = false
    /// In place of the line of steps, when there is one step only.
    private(set) var title: LocalizedStringResource?

    init(step: Setup, assistant: Assistant, go: @escaping (Setup) -> Void, later: @escaping () -> Void, close: @escaping () -> Void) {
        (self.step, self.assistant, self.go, self.later, self.close) = (step, assistant, go, later, close)
    }

    func with(isGuide: Bool, title: LocalizedStringResource? = nil) -> SetupFlow {
        var flow = self
        (flow.isGuide, flow.title) = (isGuide, title)
        return flow
    }

    func next() { go(step.next(with: assistant)) }
}

/// What all steps have in common: the bar with the line of steps, and the button at the bottom.
struct StepPage<Content: View, Dock: View>: View {
    let flow: SetupFlow
    /// The step before this one, if there is a way back.
    var back: Setup?
    /// What "Later" does, if the owner may go on without this step.
    var later: (() -> Void)?
    @ViewBuilder let content: Content
    @ViewBuilder let dock: Dock

    var body: some View {
        Page { content.environment(\.stepNumber, flow.title == nil ? flow.step.number : nil) }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if Dock.self != EmptyView.self {
                    VStack(spacing: 4) { dock }
                        .padding(EdgeInsets(top: 28, leading: Layout.margin, bottom: 0, trailing: Layout.margin))
                        .background {
                            VStack(spacing: 0) {
                                LinearGradient(colors: [.page.opacity(0), .page], startPoint: .top, endPoint: .bottom).frame(height: 24)
                                Color.page
                            }
                            .ignoresSafeArea()
                        }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let back {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { flow.go(back) } label: { Label { Text(.commonBack) } icon: { Image(systemName: "chevron.left") } }
                    }
                }
                ToolbarItem(placement: .principal) {
                    if let title = flow.title {
                        Text(title).type(.headline).foregroundStyle(.ink)
                    } else if let number = flow.step.number {
                        StepsBar(now: number)
                    } else {
                        Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) // without anything in it the bar goes away
                    }
                }
                if flow.isGuide {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(action: flow.close) { Label { Text(.commonClose) } icon: { Image(systemName: "xmark") } }
                    }
                } else if let later {
                    ToolbarItem(placement: .topBarTrailing) { Button(action: later) { Text(.commonLater).type(.button) } }
                }
            }
    }
}

/// The numbered steps, as a small line.
private struct StepsBar: View {
    let now: Int

    var body: some View {
        HStack(spacing: 0) {
            ForEach(1...Setup.numbers, id: \.self) { step in
                if step > 1 { Rectangle().fill(step <= now ? .liveFill : .hairline).frame(width: 22, height: 2) }
                if step < now {
                    Circle().fill(.liveFill).frame(width: 8, height: 8)
                } else if step == now {
                    Circle().strokeBorder(.ink, lineWidth: 2.5).frame(width: 12, height: 12)
                } else {
                    Circle().strokeBorder(.outline, lineWidth: 1.5).frame(width: 8, height: 8)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(.commonStep(n: now, total: Setup.numbers)))
    }
}
