import SwiftUI

/// Whether an AI can operate this iPhone. The app does what an AI does: it calls its own address, and has a button on the
/// page pressed (`TestTarget`).
@MainActor @Observable
final class SelfTest {
    struct Leg {
        let mark: Mark
        let title: LocalizedStringResource
        let why: String?
    }
    private let model: AppModel
    private(set) var isRunning = true
    private(set) var isPressed = false
    /// Why the call failed.
    private var why: String?

    init(_ model: AppModel) { self.model = model }

    var hasPassed: Bool { !isRunning && legs.allSatisfy { $0.mark == .passed } }

    /// What doesn't work, for a page of its own.
    var fault: Condition? {
        guard !isRunning, let broken = legs.firstIndex(where: { $0.mark != .passed }) else { return nil }
        switch broken {
        case 0: return .fault(model.problem ?? "vpn")
        case 1: return Condition(mark: .fail, title: .failRelay, detail: say(.whyNetwork), fix: .retry)
        case 2: return .fault(model.status?.phone ?? "")
        default: return why == nil ? Condition(mark: .fail, title: .failMissed, detail: say(.whyMissed), fix: .retry) : Condition(mark: .fail, title: .testFailed, detail: why, fix: .retry)
        }
    }

    func pressed() { isPressed = true }

    func run() async {
        (isRunning, isPressed, why) = (true, false, nil)
        await model.retry()
        try? await Task.sleep(for: .seconds(1)) // for the page to come to rest
        let patience = model.services.patience
        await wait(max(10, 2 * patience)) { !model.isStarting }
        // Right after the first start the relay may be behind: one try to reach it takes up to 15 seconds.
        await wait(max(5, patience)) { model.status?.relay == "ready" }
        let start = Date.now
        var pause = 1.0
        while true {
            why = await model.press(say(.testTargetIos))
            if why == nil { await wait(1) { isPressed } }
            guard !Task.isCancelled else { return }
            // The phone's screen reader may have started just now, or something lay over the button for a moment.
            guard why != nil || !isPressed, model.status?.relay == "ready", model.status?.phone == "ready",
                  pause - start.timeIntervalSinceNow < patience else { break }
            try? await Task.sleep(for: .seconds(pause))
            pause *= 2
        }
        // With one of the others broken this one can't work, and says nothing new.
        if model.status?.relay != "ready" || model.status?.phone != "ready", why != nil { why = say(.testBlocked) }
        if Demo.isPressed { isPressed = true }
        isRunning = false
    }

    private func wait(_ seconds: Double, until isDone: () -> Bool) async {
        for _ in 0..<Int(seconds * 4) where !isDone() && !Task.isCancelled { try? await Task.sleep(for: .milliseconds(250)) }
    }

    var legs: [Leg] {
        [
            leg(.testLegVpn, model.status == nil ? model.problem ?? say(.testVpnSilent) : "ready"),
            leg(.testLegRelayIos, model.status?.relay),
            leg(.testLegPhone, model.status?.phone),
            leg(.testLegPress, why ?? (isPressed ? "ready" : say(.testMissedIos))),
        ]
    }

    /// The same for the owner to read once one is broken: what comes after it is not known.
    var line: [Leg] {
        let all = legs
        guard let broken = all.firstIndex(where: { $0.mark != .passed }) else { return all }
        return all.enumerated().map { index, leg in
            index <= broken ? leg : Leg(mark: .off, title: leg.title, why: index == broken + 1 ? say(.testBlocked) : nil)
        }
    }

    /// `word`: "ready", or why not. Nil: can't be known.
    private func leg(_ title: LocalizedStringResource, _ word: String?) -> Leg {
        let isGood = word == "ready"
        let why = ["connecting", "off"].contains(word) ? say(.testNoAnswer) : word.map(explain)
        return Leg(mark: isGood ? .passed : isRunning ? .busy : word == nil ? .unknown : .fail, title: title, why: isGood || isRunning ? nil : why)
    }
}

/// The button that gets pressed. The AI finds it by its words, so they stand on the screen once and stay until the end. The owner may
/// press it as well.
struct TestTarget: View {
    let test: SelfTest

    var body: some View {
        Button { test.pressed() } label: {
            HStack(spacing: 10) {
                ZStack {
                    Circle().strokeBorder(test.isPressed ? .liveFill : .outline, lineWidth: 2)
                    if test.isPressed { Circle().fill(.liveFill) }
                }
                .frame(width: 18, height: 18).accessibilityHidden(true)
                Text(test.hasPassed ? .testPressed : .testTargetIos).type(.button).foregroundStyle(test.hasPassed ? .live : .ink)
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .overlay { Capsule().strokeBorder(test.isPressed ? .liveFill : .outline, lineWidth: 2) }
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .animation(Motion.change, value: test.isPressed)
    }
}

/// The same, large, on a page of its own.
struct LargeTestTarget: View {
    let test: SelfTest

    var body: some View {
        Button { test.pressed() } label: {
            VStack(spacing: 10) {
                Circle().strokeBorder(test.isPressed ? .liveFill : .outline, lineWidth: 4).frame(width: 96, height: 96)
                    .overlay { if test.isPressed { Circle().fill(.liveFill).frame(width: 44, height: 44) } }
                    .accessibilityHidden(true)
                Text(test.hasPassed ? .testPressed : .testTargetIos).type(.headline).foregroundStyle(test.hasPassed ? .live : .ink)
            }
            .padding(.horizontal, 16)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .animation(Motion.change, value: test.isPressed)
    }
}
