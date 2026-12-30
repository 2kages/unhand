import Foundation

/// How one part of the line is doing, and what the owner can do about it.
struct Condition {
    enum Fix { case retry, pairAgain, open, connectAgain }
    let mark: Mark
    let title: LocalizedStringResource
    var detail: String?
    var fix: Fix?
}

extension AppModel {
    /// "Allow control".
    var control: Condition {
        if step == .paused { return Condition(mark: .off, title: .controlOff, detail: say(.controlOffBody)) }
        if let problem { return Condition(mark: .fail, title: .controlProblem, detail: explain(problem), fix: .retry) }
        if isLoadingImage { return Condition(mark: .busy, title: .controlLoading, detail: say(.controlLoadingBody)) }
        guard let status, !isStarting else {
            return Condition(mark: .busy, title: .controlStarting, detail: isAsking ? say(.controlAsking) : nil)
        }
        let why = explain(status.phone)
        switch status.phone {
        case "ready" where status.network == "none" && needsAirplaneMode: return Condition(mark: .live, title: .controlAirplane, detail: say(.controlAirplaneBody))
        case "ready": return Condition(mark: .live, title: .controlReady)
        case "mobile-data": return Condition(mark: .wait, title: .controlWifi, detail: why)
        case "pairing-rejected": return Condition(mark: .wait, title: .controlPairAgain, detail: why, fix: .pairAgain)
        default: return Condition(mark: .fail, title: .controlUnreachable, detail: why, fix: .retry)
        }
    }

    /// "MCP on".
    var mcp: Condition {
        if !isOpen { return Condition(mark: .off, title: .mcpOff, detail: say(.mcpOffBody)) }
        // Without a status the control is still starting, and the network is not known yet.
        guard step == .on, problem == nil, let status, control.mark == .live else { return Condition(mark: .off, title: .mcpWaitControl) }
        guard status.network != "none" else { return Condition(mark: .busy, title: .mcpWaitNetwork, detail: say(.mcpWaitNetworkBody)) }
        if status.relay == "ready" { return Condition(mark: .live, title: .mcpOn) }
        let why = ["connecting", "off"].contains(status.relay) ? say(.mcpConnectingBody) : status.relay
        return Condition(mark: .busy, title: .mcpConnecting, detail: why, fix: isStuck ? .connectAgain : nil)
    }

    /// The one state on the first screen: what is in the way of the AI, or that nothing is.
    var whole: Condition {
        let (control, mcp) = (control, mcp)
        if control.mark != .live || status?.network == "none" && needsAirplaneMode { return control }
        if !isOpen { return Condition(mark: .wait, title: .mcpIsOff, detail: say(.mcpOffBody), fix: .open) }
        return mcp.mark == .live ? Condition(mark: .live, title: .controlReady, detail: say(.controlKeep)) : mcp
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
}
