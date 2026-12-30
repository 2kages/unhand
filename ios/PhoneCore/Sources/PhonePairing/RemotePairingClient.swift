// Ported from idevice 0.1.69, src/remote_pairing/mod.rs, Copyright (c) 2026 Jackson Coxson, MIT (ios/licenses/idevice-MIT.txt).
// Not ported: pairing by calling the phone (`pair`). Here the phone calls, see PairableHost.swift.
import CryptoKit
import Foundation
import PhoneBytes

/// Gets into a phone that we are paired with: `attemptPairVerify`, `validatePairing`, then `createTcpListener`.
/// One task at a time.
public final class RemotePairingClient: @unchecked Sendable {
    private static let wireProtocolVersion = 19

    private let inner: RpPairingSocket
    /// Who we say we are. Only pairing anew would send it.
    public let sendingHost: String
    private var sequenceNumber = 0
    private var encryptedSequenceNumber: UInt64 = 0

    /// The secret that both sides have after `validatePairing`. The tunnel is opened with it.
    public private(set) var encryptionKey = Data(count: 32)
    private var clientCipher = SymmetricKey(size: .bits256)
    private var serverCipher = SymmetricKey(size: .bits256)

    public init(_ inner: RpPairingSocket, _ sendingHost: String) { (self.inner, self.sendingHost) = (inner, sendingHost) }

    /// Ends the connection. The Rust core held it until the tunnel stood and the services were listed, so hold this client
    /// as long: a `Socket` ends by itself as soon as nobody has it.
    public func close() { inner.stream.close() }

    /// The first exchange. Only the pairing service answers it.
    public func attemptPairVerify() async throws {
        try await sendPlain(["request": ["_0": ["handshake": ["_0": [
            "hostOptions": ["attemptPairVerify": true],
            "wireProtocolVersion": Self.wireProtocolVersion,
        ] as [String: Any]]]]])
        guard try await dig(inner.receivePlain(), "response", "_1", "handshake", "_0") != nil else {
            throw Failure("missing handshake response in attemptPairVerify")
        }
    }

    /// Shows the phone that we are who it was paired with. Throws `RemotePairingError.pairVerifyFailed` if it does not
    /// know us; any other error says nothing about the pairing.
    public func validatePairing(_ file: RpPairingFile) async throws {
        let own = Curve25519.KeyAgreement.PrivateKey()
        let ownPublic = own.publicKey.rawRepresentation
        try await sendVerify([TLV8Entry(.state, Data([1])), TLV8Entry(.publicKey, ownPublic)], startNewSession: true)

        let answer = try await receiveVerified()
        guard let device = answer.first(where: { $0.type == .publicKey })?.data else { throw Failure("missing public key in pair-verify TLV data") }
        guard device.count == 32 else { throw Failure("not enough bytes: expected 32, got \(device.count)") }
        let shared = try own.sharedSecretFromKeyAgreement(with: .init(rawRepresentation: device)).withUnsafeBytes { Data($0) }
        encryptionKey = shared

        let name = Data(file.identifier.utf8)
        let signature = try file.privateKey.signature(for: ownPublic + name + device)
        let sealed = try chachaSeal([TLV8Entry(.identifier, name), TLV8Entry(.signature, signature)].serialized(),
                                    hkdf(shared, salt: "Pair-Verify-Encrypt-Salt", info: "Pair-Verify-Encrypt-Info"), nonce: stepNonce("PV-Msg03"))
        try await sendVerify([TLV8Entry(.state, Data([3])), TLV8Entry(.encryptedData, sealed)], startNewSession: false)
        _ = try await receiveVerified()

        clientCipher = hkdf(shared, info: "ClientEncrypt-main")
        serverCipher = hkdf(shared, info: "ServerEncrypt-main")
    }

    /// Has the phone wait for the tunnel's connection, and says at which port.
    public func createTcpListener() async throws -> UInt16 {
        let answer = try await sendReceiveEncryptedRequest(["request": ["_0": ["createListener": [
            "key": encryptionKey.base64EncodedString(),
            "transportProtocolType": "tcp",
        ]]]])
        guard let port = dig(answer, "createListener", "port") as? Int, let port = UInt16(exactly: port) else {
            throw Failure("missing createListener.port in response: \(answer)")
        }
        return port
    }

    private func sendReceiveEncryptedRequest(_ request: [String: Any]) async throws -> Any {
        let nonce = Data(littleEndian: encryptedSequenceNumber) + Data(count: 4)
        try await inner.sendEncrypted(chachaSeal(json(request), clientCipher, nonce: nonce), sequenceNumber)
        sequenceNumber += 1

        let response = try await inner.receivePlain()
        guard let sealed = (dig(response, "message", "streamEncrypted", "_0") as? String).flatMap({ Data(base64Encoded: $0) }) else {
            throw Failure("missing encrypted data in streamEncrypted response")
        }
        let plain = try chachaOpen(sealed, serverCipher, nonce: nonce)
        encryptedSequenceNumber += 1
        guard let answer = try dig(JSONSerialization.jsonObject(with: plain), "response", "_1") else {
            throw Failure("missing response._1 in encrypted response")
        }
        return answer
    }

    private func sendPlain(_ value: [String: Any]) async throws {
        try await inner.sendPlain(value, sequenceNumber)
        sequenceNumber += 1
    }

    private func sendVerify(_ entries: [TLV8Entry], startNewSession: Bool) async throws {
        try await sendPlain(["event": ["_0": ["pairingData": ["_0": [
            "data": entries.serialized().base64EncodedString(),
            "kind": "verifyManualPairing",
            "startNewSession": startNewSession,
        ] as [String: Any]]]]])
    }

    /// The phone's next step. One that says it does not know us is thrown, after telling the phone that we have understood.
    private func receiveVerified() async throws -> [TLV8Entry] {
        guard let event = try await dig(inner.receivePlain(), "event", "_0") else { throw Failure("missing event._0 in pairing data response") }
        guard let data = dig(event, "pairingData", "_0", "data") else {
            if let error = dig(event, "pairingRejectedWithError") {
                throw RemotePairingError.pairingRejected(dig(error, "wrappedError", "userInfo", "NSLocalizedDescription") as? String ?? "")
            }
            throw Failure("pairing data response contained neither data nor rejection")
        }
        guard let bytes = (data as? String).flatMap({ Data(base64Encoded: $0) }) else { throw Failure("failed to deserialize pair-verify response bytes") }
        let entries = try [TLV8Entry](tlv8: bytes)
        if entries.contains(.errorResponse) {
            try await sendPlain(["event": ["_0": ["pairVerifyFailed": [String: Any]()]]])
            throw RemotePairingError.pairVerifyFailed
        }
        return entries
    }
}
