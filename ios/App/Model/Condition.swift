import Foundation

/// How one part of the line is doing, and what the owner can do about it.
struct Condition {
    enum Fix { case retry, pairAgain }
    let mark: Mark
    let title: LocalizedStringResource
    var detail: String?
    var fix: Fix?
}

extension AppModel {
    /// "Allow control".
    var control: Condition {
        if step == .paused { return Condition(mark: .off, title: .controlOff, detail: String(localized: .controlOffBody)) }
        if let problem { return Condition(mark: .fail, title: .controlProblem, detail: explain(problem), fix: .retry) }
        if isLoadingImage { return Condition(mark: .busy, title: .controlLoading, detail: String(localized: .controlLoadingBody)) }
        guard let status, !isStarting else {
            return Condition(mark: .busy, title: .controlStarting, detail: isAsking ? String(localized: .controlAsking) : nil)
        }
        let why = explain(status.phone)
        switch status.phone {
        case "ready" where status.network == "none": return Condition(mark: .live, title: .controlAirplane, detail: String(localized: .controlAirplaneBody))
        case "ready": return Condition(mark: .live, title: .controlReady, detail: String(localized: .controlReadyBodyIos))
        case "mobile-data": return Condition(mark: .wait, title: .controlWifi, detail: why)
        case "pairing-rejected": return Condition(mark: .wait, title: .controlPairAgain, detail: why, fix: .pairAgain)
        default: return Condition(mark: .fail, title: .controlUnreachable, detail: why, fix: .retry)
        }
    }

    /// "MCP on".
    var mcp: Condition {
        if !isOpen { return Condition(mark: .off, title: .mcpOff, detail: String(localized: .mcpOffBody)) }
        guard step == .on, problem == nil else { return Condition(mark: .off, title: .mcpWaitControl) }
        // Without a status the control above is still starting, and the network is not known yet.
        guard let status, control.mark == .live else { return Condition(mark: .off, title: .mcpWaitControl) }
        guard status.network != "none" else { return Condition(mark: .busy, title: .mcpWaitNetwork) }
        switch status.relay {
        case "ready": return Condition(mark: .live, title: .mcpOn, detail: String(localized: .mcpOnBody))
        case "connecting", "off": return Condition(mark: .busy, title: .mcpConnecting)
        case let why: return Condition(mark: .busy, title: .mcpConnecting, detail: why)
        }
    }

    /// Can the AI use this phone? In one sentence.
    var sentence: LocalizedStringResource {
        if step == .paused { return .homePaused }
        switch control.mark {
        case .busy: return .homeStarting
        case .live: break
        default: return .homeAction
        }
        if !isOpen { return .homeClosed }
        if status?.network == "none" { return .homeOffline }
        return status?.relay == "ready" ? .homeLiveIos : .homeRelay
    }

    /// The test needs both switches.
    var canTest: Bool { step != .paused && isOpen }
}
