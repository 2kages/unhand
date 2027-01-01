import Foundation

/// How one part of the line is doing, and what the owner can do about it.
struct Condition {
    enum Fix { case retry, pairAgain, open, connectAgain, addShortcut, reconnect }
    let mark: Mark
    let title: LocalizedStringResource
    var detail: String?
    var fix: Fix?
    /// What it is about, for a page of its own.
    var symbol: String?

    /// What is broken, by its name, and what to do about it: the same words in the setup and after it.
    static func fault(_ why: String) -> Self {
        switch why {
        case "vpn-refused": Self(mark: .fail, title: .failVpnRefused, detail: explain(why), fix: .retry, symbol: "key")
        case "vpn", "tunnel-off": Self(mark: .fail, title: .failVpn, detail: explain(why), fix: .retry, symbol: "key")
        case "download": Self(mark: .fail, title: .failDownload, detail: say(.whyNetwork), fix: .retry)
        // The app is started again then, and tries again by itself.
        case "restart-needed": Self(mark: .wait, title: .failRestart, detail: say(.whyRestart), symbol: "arrow.clockwise")
        case "mobile-data": Self(mark: .wait, title: .controlWifi, detail: explain(why), symbol: "wifi")
        case "pairing-rejected": Self(mark: .wait, title: .controlPairAgain, detail: explain(why), fix: .pairAgain, symbol: "iphone.and.arrow.forward")
        default: Self(mark: .fail, title: .controlUnreachable, detail: explain(why), fix: .retry)
        }
    }
}

extension AppModel {
    /// "Allow control".
    var control: Condition {
        if step == .paused { return Condition(mark: .off, title: .controlOff, detail: say(.controlOffBody)) }
        if let problem { return .fault(problem) }
        if isLoadingImage { return Condition(mark: .busy, title: .controlLoadingIos, detail: say(.controlLoadingBody)) }
        guard let status, !isStarting else {
            return Condition(mark: .busy, title: .controlStarting, detail: isAsking ? say(.controlAsking) : nil)
        }
        guard status.phone == "ready" else { return status.phone == "mobile-data" ? onMobile : .fault(status.phone) }
        return isInAirplaneMode ? Condition(mark: .live, title: .controlAirplaneIos, detail: say(.controlAirplaneBody)) : Condition(mark: .live, title: .controlReady)
    }

    /// Only Airplane Mode or Wi-Fi helps. The app can do something about it if there is the shortcut. In the first setup Apple's tools
    /// have to be downloaded as well, which takes the internet, so there it is Wi-Fi alone.
    private var onMobile: Condition {
        guard setup > .start else { return Condition(mark: .wait, title: .obWifiTitle, symbol: "wifi") }
        var condition = Condition.fault("mobile-data")
        guard services.reconnect != nil else { return condition }
        (condition.detail, condition.fix) = shortcut == .missing ? (say(.reconnectAddBody), .addShortcut) : (say(.reconnectGoBody), .reconnect)
        return condition
    }

    /// Control is open, and the owner turned on Airplane Mode for it.
    var isInAirplaneMode: Bool { needsAirplaneMode && status?.phone == "ready" && status?.network == "none" }

    /// "Let AIs connect".
    var mcp: Condition {
        if !isOpen { return Condition(mark: .off, title: .mcpOff, detail: say(.mcpOffBodyIos)) }
        // Without a status the control is still starting, and the network is not known yet.
        guard step == .on, problem == nil, let status, control.mark == .live else { return Condition(mark: .off, title: .mcpWaitControl) }
        guard status.network != "none" else { return Condition(mark: .busy, title: .mcpWaitNetwork, detail: say(.mcpWaitNetworkBody)) }
        if status.relay == "ready" { return Condition(mark: .live, title: .mcpOn) }
        let why = ["connecting", "off"].contains(status.relay) ? say(.mcpConnectingBody) : status.relay
        return Condition(mark: .busy, title: .mcpConnectingIos, detail: why, fix: .connectAgain)
    }

    /// The one state on the first screen: what is in the way of the AI, or that nothing is.
    var whole: Condition {
        let (control, mcp) = (control, mcp)
        if control.mark != .live || isInAirplaneMode { return control }
        if !isOpen { return Condition(mark: .wait, title: .mcpIsOff, detail: say(.mcpOffBodyIos), fix: .open) }
        return mcp.mark == .live ? Condition(mark: .live, title: .controlReady, detail: say(.controlKeep)) : mcp
    }

    /// Can an AI use this phone? `whole` says why.
    var sentence: LocalizedStringResource {
        let mark = whole.mark
        if mark == .live, !isInAirplaneMode { return .homeLiveIos }
        return mark == .live || mark == .busy ? .homeNotYet : .homeCannot
    }
}
