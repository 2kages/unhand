import NetworkExtension

/// The VPN profile that runs the tunnel. iOS asks the owner about it once.
@MainActor
final class Vpn: TunnelControl {
    private var manager: NETunnelProviderManager?
    /// Whether the app has been on the screen since it started.
    var isShown = false
    var isOn: Bool { manager?.connection.status == .connected }
    /// The owner has not agreed to it yet.
    var isNew: Bool { manager == nil }

    func load() async { manager = try? await NETunnelProviderManager.loadAllFromPreferences().first }

    func turnOn() async throws {
        let manager = manager ?? NETunnelProviderManager()
        let tunnel = NETunnelProviderProtocol()
        tunnel.providerBundleIdentifier = Bundle.main.bundleIdentifier! + ".tunnel"
        tunnel.serverAddress = say(.sysVpnServer)
        tunnel.disconnectOnSleep = false
        manager.protocolConfiguration = tunnel
        manager.localizedDescription = "Unhand"
        manager.isEnabled = true
        // The first time, iOS asks the owner.
        do { try await manager.saveToPreferences() } catch { throw Core.Failure(why: "vpn-refused") }
        try await manager.loadFromPreferences()
        self.manager = manager
        // The one before may be ending just now, as this app was closed and opened again.
        for _ in 0..<50 where manager.connection.status == .disconnecting { try await Task.sleep(for: .milliseconds(100)) }
        // It ends when this app is closed.
        try manager.connection.startVPNTunnel(options: ["app": getpid() as NSNumber])
        for _ in 0..<150 where !isOn { try await Task.sleep(for: .milliseconds(100)) }
        guard isOn else { throw Core.Failure(why: "vpn") }
    }

    func turnOff() async throws {
        guard let manager else { return }
        manager.connection.stopVPNTunnel()
        for _ in 0..<50 where manager.connection.status != .disconnected { try await Task.sleep(for: .milliseconds(100)) }
    }

    /// Asks the tunnel, which answers with its status. Nil: it does not answer.
    func ask(_ what: String, with: String?) async -> Status? {
        guard isOn, let session = manager?.connection as? NETunnelProviderSession,
              let word = try? JSONEncoder().encode(Word(what: what, with: with, app: getpid(), isShown: isShown)) else { return nil }
        let (answers, tell) = AsyncStream<Data?>.makeStream()
        guard (try? session.sendProviderMessage(word) { tell.yield($0) }) != nil else { return nil }
        // iOS does not promise an answer.
        let limit = Task { try await Task.sleep(for: .seconds(5)); tell.finish() }
        defer { limit.cancel() }
        for await answer in answers { return answer.flatMap { try? JSONDecoder().decode(Status.self, from: $0) } }
        return nil
    }
}

/// As `status` in `core/src/relay.rs` writes it.
struct Status: Codable, Equatable {
    /// "ready", or why not.
    let relay: String, phone: String
    /// How many commands were done since the tunnel started.
    let calls: Int
    /// "wifi", "mobile" or, as in Airplane Mode, "none".
    let network: String
    /// How many times an AI has connected to the address since the tunnel started. That isn't a command yet.
    var hellos: Int?
    /// The AI that asks to sign in and waits for the owner's tap, and those that signed in, the newest first (`core/src/signin.rs`).
    var asking: Asking?
    var grants: [Grant]?
    /// Only in the answer to "tap": whether it was the number on the AI's page.
    var right: Bool?

    /// Which of the apps that this one asked about are on the phone. Nil: not looked.
    var apps: [String]?

    /// Who an AI is. `host`: where its maker takes the access, or "localhost" for a program on a computer. `sure`: `name` is the
    /// relay's name for that host. Else it is only what the AI calls itself.
    struct Asking: Codable, Equatable, Identifiable {
        let name: String, host: String, sure: Bool
        /// One of them is on the AI's sign-in page.
        let numbers: [String]
        var id: String { ([name, host] + numbers).joined(separator: " ") }
    }

    struct Grant: Codable, Hashable, Identifiable {
        /// What the core knows it by.
        let grant: String
        let name: String, host: String, sure: Bool
        /// Seconds since 1970.
        let since: Double
        var id: String { grant }
    }
    /// Whether AIs may open the locked phone: "ready", "off", or "stopped" after a try that failed.
    var unlock: String?
}
