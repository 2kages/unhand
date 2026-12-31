import Network
import NetworkExtension
import UserNotifications
import os

/// Leads the phone back to itself: what is sent to 10.7.0.1 comes back as if it came from there, so that the phone's own
/// control services answer as they would to a computer. No other traffic comes this way.
///
/// The core runs in here and not in the app, because iOS stops an app that is not in front, but not its tunnel. It is there
/// for the app all the same: once that is closed, nothing of it goes on.
///
/// The way back to the phone itself (10.7.0.1, `turned`), and watching the real networks beside the tunnel (`paths`), are
/// adapted from Freefall, ios/Route/RouteProvider.swift, Copyright (c) 2026 Senol Dogan, MIT (licenses/Freefall-MIT.txt).
/// cell-use and Pinky (Apache-2.0) go the same way.
final class PacketTunnelProvider: NEPacketTunnelProvider {
    private let queue = DispatchQueue(label: "unhand")
    private let paths = NWPathMonitor(prohibitedInterfaceTypes: [.other, .loopback])
    /// What the phone is connected to: "wifi", "mobile" or "none".
    private var network = "none"
    private var isRunning = false
    /// The app's process. 0: iOS has ended it, for its memory.
    private var app: pid_t = 0
    /// Whether the owner has the app among those they can close. If not, this ends some time after the last command.
    private var isShown = false
    private lazy var clock = DispatchSource.makeTimerSource(queue: queue)
    private static let patience = 15.0 * 60
    /// The owner was told that control is lost.
    private var isTold = false
    /// When the old screenshots were last deleted.
    private var cleaned = Date.distantPast

    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        if let app = options?["app"] as? pid_t { queue.async { self.follow(app) } }
        clock.setEventHandler { [weak self] in
            guard let self else { return }
            if cleaned.timeIntervalSinceNow < -600 {
                cleaned = .now
                Shared.keep?.clean(Shared.history)
            }
            tell()
            guard !isShown, (try? Core.call("idle")["seconds"] as? Double) ?? .infinity > Self.patience else { return }
            leave("nobody uses it")
        }
        clock.schedule(deadline: .now() + 60, repeating: 60, leeway: .seconds(20))
        clock.resume()
        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "10.7.0.1")
        let ipv4 = NEIPv4Settings(addresses: ["10.7.0.2"], subnetMasks: ["255.255.255.252"])
        ipv4.includedRoutes = [NEIPv4Route(destinationAddress: "10.7.0.1", subnetMask: "255.255.255.255")]
        ipv4.excludedRoutes = [.default()]
        settings.ipv4Settings = ipv4
        settings.mtu = 1500
        setTunnelNetworkSettings(settings) { [self] error in
            completionHandler(error)
            guard error == nil else { return }
            reflect()
            paths.pathUpdateHandler = { [weak self] path in
                guard let self else { return }
                network = path.status != .satisfied ? "none" : path.usesInterfaceType(.cellular) ? "mobile" : "wifi"
                begin()
                _ = try? Core.call("network", ["network": network])
            }
            paths.start(queue: queue)
        }
    }

    /// Fails until the phone was unlocked once after a restart: the Keychain is closed before.
    private func begin() {
        guard !isRunning, let secrets = Secrets.load(), let pairing = secrets.pairing else { return }
        var with: [String: Any] = [
            "pairing": pairing.base64EncodedString(), "history": Shared.history.path, "signins": Shared.signIns.path, "network": network, "open": Shared.isOpen,
        ]
        with["passcode"] = secrets.passcode
        isRunning = (try? Core.call("start", secrets.account.merging(with) { $1 })) != nil
    }

    override func wake() {
        queue.async { [self] in
            begin()
            _ = try? Core.call("woke")
        }
    }

    /// The app asks for the status, and gets what the core said to its word with it. Before it: "open" or "closed" to let AIs call in or not, "account" when the address is
    /// another one, "passcode" when that is, "private" to run nothing for a few seconds because the owner types it, "woke" to look for the phone again, "talk" to have ChatGPT listen in the background, "expect" when the owner goes to
    /// add an AI, with its name if the relay knows it, "allow" or "deny" for one that asks to sign in, "remove" with the AI whose access they take away, "apps" with the ids of apps to look for on this phone.
    override func handleAppMessage(_ message: Data, completionHandler: ((Data?) -> Void)?) {
        queue.async { [self] in
            guard let word = try? JSONDecoder().decode(Word.self, from: message) else {
                completionHandler?(nil)
                return
            }
            isShown = word.isShown
            follow(word.app)
            begin()
            var said: [String: Any] = [:]
            switch word.what {
            case let what where ["open", "closed"].contains(what): _ = try? Core.call("let_in", ["open": what == "open"])
            case "account": _ = Secrets.load().map { try? Core.call("account", $0.account) }
            case "passcode": _ = Secrets.load().map { try? Core.call("passcode", $0.passcode.map { ["passcode": $0] } ?? [:]) }
            case let what where ["woke", "talk", "private"].contains(what): _ = try? Core.call(what)
            case let what where ["allow", "deny"].contains(what): said = (try? Core.call("answer", ["yes": what == "allow"])) ?? [:]
            case "expect": _ = try? Core.call("expect", ["name": word.with ?? ""])
            case "apps": _ = try? Core.call("apps", ["ids": word.with ?? ""])
            case "remove": _ = try? Core.call("remove", ["grant": word.with ?? ""])
            default: break
            }
            completionHandler?((try? Core.call("status")).flatMap { try? JSONSerialization.data(withJSONObject: $0.merging(said) { status, _ in status }) })
        }
    }

    /// Tells the owner once when only Airplane Mode helps. If the app is in front, iOS shows nothing of it, and the app sees to it.
    private func tell() {
        let phone = (try? Core.call("status"))?["phone"] as? String, center = UNUserNotificationCenter.current(), id = "reconnect"
        if phone == "ready", isTold {
            isTold = false
            center.removeDeliveredNotifications(withIdentifiers: [id])
        }
        guard phone == "mobile-data", !isTold, let words = Shared.notice, words.count == 2 else { return }
        isTold = true
        let notice = UNMutableNotificationContent()
        (notice.title, notice.body, notice.sound) = (words[0], words[1], .default)
        center.add(UNNotificationRequest(identifier: id, content: notice, trigger: nil))
    }

    /// The core belongs to this process and this tunnel, so all of it ends together.
    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        _ = try? Core.call("stop")
        completionHandler()
        exit(0)
    }

    /// Ends all of it from in here. Nobody starts it again but the app.
    private func leave(_ why: String) {
        Logger().notice("The tunnel ends: \(why, privacy: .public)")
        _ = try? Core.call("stop")
        cancelTunnelWithError(nil)
        queue.asyncAfter(deadline: .now() + 1) { exit(0) }
    }

    /// Ends all of it as soon as the owner closes the app. The app can't do that itself: when it is not in front it sleeps,
    /// and iOS ends it without a word.
    private func follow(_ pid: pid_t) {
        guard pid != app else { return }
        app = pid
        Thread.detachNewThread { [self] in
            let isClosed = Self.outlive(pid)
            queue.async { [self] in
                guard pid == app else { return }
                if isClosed { leave("the app was closed") } else { (app, isShown) = (0, false) }
            }
        }
    }

    /// Waits for the end of a process. The answer: whether it was closed. If not, iOS has ended it for its memory, which its
    /// owner doesn't notice, or can't tell.
    private static func outlive(_ pid: pid_t) -> Bool {
        let events = kqueue()
        defer { close(events) }
        var end = kevent(ident: UInt(pid), filter: Int16(EVFILT_PROC), flags: UInt16(EV_ADD), fflags: NOTE_EXIT | UInt32(NOTE_EXIT_DETAIL), data: 0, udata: nil)
        var told = kevent()
        let isTold = kevent(events, &end, 1, &told, 1, nil) == 1 && Int32(told.flags) & EV_ERROR == 0
        Logger().notice("The app \(pid) ended: \(isTold), \(told.data)")
        return isTold && told.data & Int(NOTE_EXIT_MEMORY) == 0
    }

    private func reflect() {
        packetFlow.readPackets { [weak self] packets, families in
            guard let self else { return }
            packetFlow.writePackets(packets.map(Self.turned), withProtocols: families)
            reflect()
        }
    }

    /// Sender and receiver exchanged. The checksums stay right, since they are sums.
    private static func turned(_ packet: Data) -> Data {
        guard packet.count >= 20, packet[packet.startIndex] >> 4 == 4 else { return packet }
        var packet = packet
        packet.withUnsafeMutableBytes { bytes in (12..<16).forEach { bytes.swapAt($0, $0 + 4) } }
        return packet
    }
}
