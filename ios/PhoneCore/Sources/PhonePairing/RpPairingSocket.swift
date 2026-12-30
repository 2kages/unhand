// Ported from idevice 0.1.69, src/remote_pairing/socket.rs, Copyright (c) 2026 Jackson Coxson, MIT (ios/licenses/idevice-MIT.txt).
import Foundation
import PhoneBytes

/// The messages of pairing: JSON after "RPPairing" and its length in two bytes, big end first.
public struct RpPairingSocket: Sendable {
    private static let magic = Data("RPPairing".utf8)

    let stream: ByteStream
    private let originatedBy: String

    /// For the side that calls: we want into the device.
    public init(_ stream: ByteStream) { (self.stream, originatedBy) = (stream, "host") }

    private init(stream: ByteStream, originatedBy: String) { (self.stream, self.originatedBy) = (stream, originatedBy) }

    /// For the side that is called and paired with, see `PairableHost`.
    public static func newDevice(_ stream: ByteStream) -> RpPairingSocket { RpPairingSocket(stream: stream, originatedBy: "device") }

    func sendPlain(_ value: [String: Any], _ sequence: Int) async throws {
        try await send(["plain": ["_0": value]], sequence)
    }

    func sendEncrypted(_ sealed: Data, _ sequence: Int) async throws {
        try await send(["streamEncrypted": ["_0": sealed.base64EncodedString()]], sequence)
    }

    private func send(_ message: [String: Any], _ sequence: Int) async throws {
        let body = try json(["message": message, "originatedBy": originatedBy, "sequenceNumber": sequence])
        guard let count = UInt16(exactly: body.count) else { throw Failure("pairing message too long: \(body.count) bytes") }
        try await stream.write(Self.magic + Data(bigEndian: count) + body)
    }

    /// What is in a plain message; any other message as a whole.
    func receivePlain() async throws -> Any {
        // Every message starts with it. Another service on the port is found out here, so its bytes are not read as a length.
        guard try await stream.read(exactly: Self.magic.count) == Self.magic else { throw Failure("not a pairing message") }
        let count = try await stream.read(exactly: 2).reduce(0) { $0 << 8 | Int($1) }
        let message = try await JSONSerialization.jsonObject(with: stream.read(exactly: count))
        return dig(message, "message", "plain", "_0") ?? message
    }
}
