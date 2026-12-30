// The way to the phone's own control services: over the phone's loopback (inside the app), or over the Wi-Fi (Mac tests).
//
// The address pair 10.7.0.1 / 10.7.0.2, and keeping the link when the phone moves to mobile data, are adapted from Freefall,
// mac/src/alone.rs, Copyright (c) 2026 Senol Dogan, MIT (ios/licenses/Freefall-MIT.txt).
import Foundation
import PhoneBytes
import PhonePairing
import PhoneTcp
import PhoneXPC

/// How to get to the phone.
struct Route: Sendable {
    /// The record made by `Offer`.
    let pairing: Data
    /// Where the pairing service was last found (0: not known).
    var port: UInt16 = 0
    /// The phone's address. nil: this is the phone, and the app's packet tunnel leads back to it.
    var host: String?
}

struct Link: Sendable {
    let handle: AdapterHandle
    let services: RsdServices
    /// Where the list of services is had, which also tells whether the connection still works.
    let entry: UInt16
    /// The pairing service's port, to try first next time.
    let port: UInt16

    /// The app's packet tunnel sends back what goes to `peer`, as if it came from there. `own` is the phone's end of it.
    private static let peer = "10.7.0.1", own = "10.7.0.2"
    /// iOS hands out ports in order from here, so a service started at boot sits near the start.
    private static let firstPort: UInt16 = 49152

    func has(_ service: String) -> Bool { services.rsd.services[service] != nil }

    /// `search`: how long to look for the pairing service if it is not where it was, in seconds.
    static func connect(_ route: Route, search: Double) async throws -> Link {
        guard let pairing = try? RpPairingFile.fromBytes(route.pairing) else { throw Failure(Reason.notPaired) }
        let way = try Way(host: route.host ?? peer, interface: route.host == nil ? tunnel() : nil)
        let (port, client) = try await find(route.port, way, search)
        defer { client.close() }
        // Verify only: a pairing the phone no longer knows must fail here, not start a new one. Other failures pass by themselves.
        let isKnown = try await step("verify", 6) {
            do { try await client.validatePairing(pairing) } catch RemotePairingError.pairVerifyFailed { return false }
            return true
        }
        guard isKnown else { throw Failure(Reason.notPaired) }
        let next = try await step("listener", 5) { try await client.createTcpListener() }
        let stream = try await step("tunnel port", 3) { try await way.dial(next) }
        let tunnel = try await step("tunnel", 6) { try await connectTlsPskTunnelNative(stream: stream, key: client.encryptionKey) }
        let adapter = try Adapter(tunnel: tunnel.stream, own: tunnel.info.clientAddress, peer: tunnel.info.serverAddress)
        adapter.setMss(max(0, Int(tunnel.info.mtu) - 60))
        let handle = adapter.toAsyncHandle(), entry = tunnel.info.serverRsdPort
        do {
            let stream = try await step("services", 5) { try await handle.connect(port: entry) }
            let rsd = try await step("services", 6) { try await RsdHandshake(stream: stream) }
            return Link(handle: handle, services: RsdServices(rsd, through: handle), entry: entry, port: port)
        } catch {
            handle.close()
            throw error
        }
    }

    /// The tunnel's interface. What the extension itself sends goes past its tunnel unless bound to it.
    private static func tunnel() throws -> UInt32 {
        guard let own = try Interface.all().first(where: { $0.address == own }), own.index != 0 else { throw Failure(Reason.noTunnel) }
        if own.isMobile { throw Failure(Reason.onMobile) }
        return own.index
    }

    struct Way: Sendable {
        let host: String
        let interface: UInt32?

        func dial(_ port: UInt16) async throws -> Socket { try await Socket.connect(host: host, port: port, interface: interface) }

        /// Only the pairing service answers this; another listener on the port refuses it or stays silent.
        fileprivate func knock(_ port: UInt16, patience: Double) async -> RemotePairingClient? {
            guard let stream = try? await within("dial", patience, { try await dial(port) }) else { return nil }
            let client = RemotePairingClient(RpPairingSocket(stream), "Unhand")
            do { try await within("knock", patience) { try await client.attemptPairVerify() } } catch {
                client.close()
                return nil
            }
            return client
        }
    }

    /// The pairing service: where it was last time, or else the first port from `firstPort` that answers as it.
    static func find(_ port: UInt16, _ way: Way, _ search: Double) async throws -> (UInt16, RemotePairingClient) {
        if port != 0, let client = await way.knock(port, patience: 3) { return (port, client) }
        return try await withThrowingTaskGroup(of: (UInt16, RemotePairingClient)?.self) { group in
            var ports = (firstPort...UInt16.max).makeIterator()
            func more() {
                guard let port = ports.next() else { return }
                group.addTask { await way.knock(port, patience: 0.7).map { (port, $0) } }
            }
            group.addTask {
                try await Task.sleep(for: .seconds(search))
                throw Failure(Reason.noService)
            }
            for _ in 0..<32 { more() }
            defer { group.cancelAll() }
            while let found = try await group.next() {
                if let found { return found }
                more()
            }
            throw Failure(Reason.noService)
        }
    }
}

/// `within`, with what was being done in front of any failure but one that only the owner can do something about.
func step<T: Sendable>(_ what: String, _ seconds: Double, _ work: @escaping @Sendable () async throws -> T) async throws -> T {
    try await within(what, seconds) {
        do { return try await work() } catch let error where !Reason.all.contains("\(error)") { throw Failure("\(what): \(error)") }
    }
}
