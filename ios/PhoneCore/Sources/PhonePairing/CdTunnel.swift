// Ported from idevice 0.1.69, src/remote_pairing/tunnel.rs and src/tunnel.rs, Copyright (c) 2026 Jackson Coxson, MIT (ios/licenses/idevice-MIT.txt).
import Foundation
import PhoneBytes

public struct TunnelInfo: Equatable, Sendable {
    /// Our address in the tunnel (IPv6), and the phone's.
    public let clientAddress: String
    public let serverAddress: String
    public let mtu: UInt16
    /// Where the phone lists its services, inside the tunnel.
    public let serverRsdPort: UInt16
}

public struct CdTunnel: Sendable {
    public let info: TunnelInfo
    /// IPv6 packets, one after the other, with nothing in between.
    public let stream: ByteStream
}

/// Opens the tunnel over a connection to the port that `createTcpListener` gave. `key`: the client's `encryptionKey`.
/// Closes `stream` if it fails.
public func connectTlsPskTunnelNative(stream: ByteStream, key: Data) async throws -> CdTunnel {
    do {
        let tls = try await TlsPskStream.handshake(stream, psk: key)
        return try await CdTunnel(info: handshake(tls), stream: tls)
    } catch {
        stream.close()
        throw error
    }
}

/// The phone gives us an address.
private func handshake(_ stream: ByteStream) async throws -> TunnelInfo {
    let magic = Data("CDTunnel".utf8)
    let request = try json(["type": "clientHandshakeRequest", "mtu": 16000])
    try await stream.write(magic + Data(bigEndian: UInt16(request.count)) + request)

    guard try await stream.read(exactly: magic.count) == magic else { throw Failure("CDTunnel handshake response missing magic header") }
    let count = try await stream.read(exactly: 2).reduce(0) { $0 << 8 | Int($1) }
    let response = try await JSONSerialization.jsonObject(with: stream.read(exactly: count))
    guard let client = dig(response, "clientParameters", "address") as? String else { throw Failure("missing client address in CDTunnel response") }
    guard let server = dig(response, "serverAddress") as? String else { throw Failure("missing server address in CDTunnel response") }
    func number(_ value: Any?, or other: UInt16) -> UInt16 { (value as? Int).map(UInt16.init(truncatingIfNeeded:)) ?? other }
    return TunnelInfo(clientAddress: client, serverAddress: server, mtu: number(dig(response, "clientParameters", "mtu"), or: 1500),
                      serverRsdPort: number(dig(response, "serverRSDPort"), or: 0))
}
