import SwiftUI

/// One card: the switch, how it is doing, and the check. Below it what an AI did last.
struct ControlView: View {
    let model: AppModel
    let last: Conversation?
    let open: (Conversation) -> Void
    let pairAgain: () -> Void
    @State private var check: Check?
    @State private var round: Task<Void, Never>?
    @Environment(\.scenePhase) private var phase

    /// A check goes on, or has just ended.
    private struct Check {
        let test: SelfTest
        /// The button was pressed, and it stays to be seen for a moment.
        var isShown = false
    }

    var body: some View {
        let state = look
        Page {
            LargeTitle(title)
            if isUnfinished { finish }
            card(state)
            if let last, state.isGood {
                SectionTitle(.homeLastTitle)
                Card { ConversationRow(conversation: last) { open(last) } }
            }
        }
        .withoutBar()
        .task { if Demo.checks { start() } }
        // What it says about the check is about the moment it ran.
        .onChange(of: phase) { if phase == .active, check?.test.isRunning == false { check = nil } }
        .onChange(of: model.step) { stop() }
        .onChange(of: model.isOpen) { stop() }
        .onDisappear { if check?.test.isRunning == true { stop() } }
    }

    // MARK: what it says

    private struct Look {
        let mark: Mark, title: LocalizedStringResource
        var detail: String?
        var stamp: LocalizedStringResource?
        var fix: Condition.Fix?
        var legs: [SelfTest.Leg] = []
        /// Nothing is in the way of the AI.
        var isGood = false
        /// There is no button, so the sentence is what to do.
        var isTodo = false
    }

    private var look: Look {
        if let check {
            let test = check.test
            if test.isRunning || check.isShown { return Look(mark: .busy, title: .testRunning, detail: say(.testHands), isGood: true) }
            if test.hasPassed { return Look(mark: .passed, title: .testPassed, detail: say(.controlKeep), stamp: .homeLastNow, isGood: true) }
            return Look(mark: .fail, title: .testFailed, legs: test.line)
        }
        let whole = model.whole
        // Until the setup is finished no AI can use it, so nothing is said about that.
        return Look(mark: whole.mark, title: whole.title, detail: isUnfinished ? nil : whole.detail,
                    fix: whole.fix == .connectAgain && !model.isStuck ? nil : whole.fix,
                    isGood: isWorking && !isUnfinished, isTodo: whole.fix == nil && whole.mark != .off && !isWorking)
    }

    private var title: LocalizedStringResource {
        if let check { return check.test.isRunning || check.isShown || check.test.hasPassed ? .homeLiveIos : .homeCannot }
        return isUnfinished ? .homeFinishIos : model.sentence
    }

    /// Something else is to be done first where the phone can't be controlled.
    private var isUnfinished: Bool { model.isSetupLater && isWorking }

    private var isWorking: Bool { model.whole.mark == .live && !model.isInAirplaneMode }

    // MARK: the card

    private func card(_ state: Look) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Toggle(isOn: Binding { model.step != .paused } set: { model.setPaused(!$0) }) {
                Text(.homeControl).type(.headline).foregroundStyle(.ink).frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
            }
            .tint(.liveFill)
            HStack(spacing: 10) {
                Node(mark: state.mark, touches: model.status?.calls ?? 0)
                Text(state.title).type(.bodyMedium).foregroundStyle(state.mark.color).frame(maxWidth: .infinity, alignment: .leading)
                if let stamp = state.stamp { Text(stamp).type(.stamp).foregroundStyle(.ink3) }
            }
            .padding(.top, 12)
            .accessibilityElement(children: .combine)
            if let detail = state.detail {
                Text(detail).type(state.isTodo ? .body : .detail).foregroundStyle(state.isTodo ? .ink : .ink2)
                    .frame(minHeight: state.isGood ? 40 : 0, alignment: .topLeading) // the check has another sentence, and the card must not move
                    .padding(.top, 6)
            }
            if !state.legs.isEmpty { Legs(legs: state.legs).padding(.top, 6) }
            button(state)
        }
        .padding(18)
        .modifier(CardSurface())
        .sensoryFeedback(trigger: check?.test.isRunning) { _, isRunning in isRunning == false ? (check?.test.hasPassed == true ? .success : .error) : nil }
    }

    /// At most one.
    @ViewBuilder private func button(_ state: Look) -> some View {
        Group {
            if let check, check.test.isRunning || check.isShown {
                // The button that gets pressed, where the one that started it was: the card must not move.
                TestTarget(test: check.test)
            } else if check?.test.hasPassed == false {
                fix(.commonRetry, isPrimary: true, start)
            } else if state.isGood {
                fix(.homeTestIos, isPrimary: false, start)
            } else {
                switch state.fix {
                case .retry: fix(.commonRetry, isPrimary: true) { Task { await model.retry() } }
                case .pairAgain: fix(.settingsPairAgain, isPrimary: true, pairAgain)
                case .open: fix(.mcpAllow, isPrimary: true) { model.setOpen(true) }
                case .connectAgain: fix(.mcpAgain, isPrimary: false) { Task { await model.connectAgain() } }
                case .addShortcut: fix(.reconnectAdd, isPrimary: true, model.addShortcut)
                case .reconnect: fix(.reconnectGo, isPrimary: true) { model.reconnect() }
                case nil: EmptyView()
                }
            }
        }
        .padding(.top, 16)
    }

    private func fix(_ title: LocalizedStringResource, isPrimary: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title) }.buttonStyle(.inCard(isPrimary: isPrimary))
    }

    // MARK: the check

    private func start() {
        round?.cancel()
        let test = SelfTest(model)
        check = Check(test: test)
        round = Task {
            await test.run()
            guard !Task.isCancelled, test.hasPassed else { return }
            check?.isShown = true
            try? await Task.sleep(for: .seconds(0.9))
            check?.isShown = false
            // "Just now" is true for a minute.
            guard !Demo.isOn, (try? await Task.sleep(for: .seconds(60))) != nil else { return }
            check = nil
        }
    }

    private func stop() {
        round?.cancel()
        check = nil
    }

    // MARK: setting up

    private var finish: some View {
        let isConnect = model.setup == .add
        return VStack(alignment: .leading, spacing: 14) {
            Text(isConnect ? .aiNone : .homeFinishBody(step: say(model.setup == .start ? .homeFinishTest : .homeFinishTry))).type(.body).foregroundStyle(.ink)
            Button { model.resumeSetup() } label: { Text(isConnect ? .homeFinishGo : .commonContinue) }.buttonStyle(.inCard(isPrimary: true))
        }
        .padding(18)
        .modifier(CardSurface())
    }
}

/// The parts that a command goes through, down to the one that is broken.
private struct Legs: View {
    let legs: [SelfTest.Leg]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(legs.indices, id: \.self) { index in
                LinePart(above: index == 0 ? .none : stretch(legs[index - 1]), below: index == legs.count - 1 ? .none : stretch(legs[index]), order: index, top: 12) {
                    Node(mark: legs[index].mark)
                } content: {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(legs[index].title).type(.bodyMedium).foregroundStyle(.ink)
                        if let why = legs[index].why { Text(why).type(.detail).foregroundStyle(.ink2) }
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func stretch(_ leg: SelfTest.Leg) -> Stretch { leg.mark == .passed ? .live : .cut }
}
