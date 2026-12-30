import SwiftUI

/// Whether an AI can operate this iPhone. The app does what an AI does: it calls its own address, and has a button on this
/// page pressed.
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

    /// The first part that doesn't work.
    var broken: Leg? { isRunning ? nil : legs.first { $0.mark != .passed } }

    func pressed() { isPressed = true }

    func run() async {
        (isRunning, isPressed, why) = (true, false, nil)
        await model.retry()
        try? await Task.sleep(for: .seconds(1)) // for the page to come to rest
        for _ in 0..<40 where model.isStarting { try? await Task.sleep(for: .milliseconds(250)) }
        // Right after the first start the relay may be a moment behind.
        for _ in 0..<20 where model.status?.relay != "ready" { try? await Task.sleep(for: .milliseconds(250)) }
        why = await model.press(String(localized: .testTarget))
        guard !Task.isCancelled else { return }
        // With one of the others broken this one can't work, and says nothing new.
        if model.status?.relay != "ready" || model.status?.phone != "ready", why != nil { why = String(localized: .testBlocked) }
        if Demo.isPressed { isPressed = true }
        isRunning = false
    }

    var legs: [Leg] {
        [
            leg(.testLegVpn, model.status == nil ? model.problem ?? String(localized: .testVpnSilent) : "ready"),
            leg(.testLegRelay, model.status?.relay),
            leg(.testLegPhone, model.status?.phone),
            leg(.testLegPress, why ?? (isPressed ? "ready" : String(localized: .testMissed))),
        ]
    }

    /// `word`: "ready", or why not. Nil: can't be known.
    private func leg(_ title: LocalizedStringResource, _ word: String?) -> Leg {
        let isGood = word == "ready"
        let why = ["connecting", "off"].contains(word) ? String(localized: .mcpConnecting) : word.map(explain)
        return Leg(mark: isGood ? .passed : isRunning ? .busy : word == nil ? .unknown : .fail, title: title, why: isGood || isRunning ? nil : why)
    }
}
