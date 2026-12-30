// Ported from idevice 0.1.69, src/remote_pairing/responder.rs, Copyright (c) 2026 Jackson Coxson, MIT (ios/licenses/idevice-MIT.txt).
import CryptoKit
import Foundation
import PhoneBytes

/// What we announce, and tell a phone that pairs with us.
public struct PairableHostInfo: Sendable {
    /// What the phone shows its owner.
    public var name: String
    /// The phone takes us for a computer: a Mac's model, such as "Mac17,7".
    public var model: String
    public var udid = ""
    public var identifier = ""
    public var wireProtocolVersion: UInt8 = 26
    /// 16 bytes, by which a paired phone knows our announcement.
    public var altIrk: Data
    /// Pairs with the code 000000, which nobody has to type.
    public var allowsPinlessPairing = false

    public static func generate(_ name: String, _ model: String) -> PairableHostInfo {
        PairableHostInfo(name: name, model: model, altIrk: .random(16))
    }

    /// What to announce with Bonjour as `_remotepairing-pairable-host._tcp`. `serviceIdentifier`: the announcement's name,
    /// which has to be the `identifier` of the pairing file.
    public func mdnsTxtRecords(_ serviceIdentifier: String) -> [String: String] {
        [
            "name": name,
            "identifier": serviceIdentifier,
            "authTag": computeAuthTag(altIrk: altIrk, serviceIdentifier: serviceIdentifier).base64EncodedString(),
            "model": model,
            "flags": "1",
            "ver": "\(wireProtocolVersion)",
            "minVer": "17",
        ]
    }
}

/// The side that a phone calls to pair with (iOS 27). In the words of the protocol the phone is the "host" and we are the
/// "device". One task at a time.
public final class PairableHost: @unchecked Sendable {
    private static let username = Data("Pair-Setup".utf8)

    private let inner: RpPairingSocket
    private let info: PairableHostInfo
    private var sequenceNumber = 0

    /// `inner`: made with `RpPairingSocket.newDevice`.
    public init(_ inner: RpPairingSocket, _ info: PairableHostInfo) { (self.inner, self.info) = (inner, info) }

    /// Waits until the phone has paired with us, and puts what it needs into `file`, which is to be kept from then on.
    /// `showPin` gets the code to type on the phone, unless we pair without one.
    @discardableResult
    public func accept(_ file: inout RpPairingFile, showPin: (String) async -> Void = { _ in }) async throws -> PeerDevice {
        try await handshake()
        return try await pairSetup(&file, showPin)
    }

    private func handshake() async throws {
        guard let handshake = try await dig(inner.receivePlain(), "request", "_0", "handshake", "_0") else {
            throw Failure("missing request._0.handshake._0 in device handshake")
        }
        if dig(handshake, "hostOptions", "attemptPairVerify") as? Bool == true {
            throw Failure("device requested pair-verify; only device-initiated pair-setup is supported")
        }
        try await sendPlain(["response": ["forRequestIdentifier": 0, "_1": ["handshake": ["_0": [
            "wireProtocolVersion": Int(info.wireProtocolVersion),
            "minimumSupportedWireProtocolVersion": 8,
            "deviceOptions": [
                "allowsPairSetup": true,
                "allowsPinlessPairing": info.allowsPinlessPairing,
                "allowsIncomingTunnelConnections": false,
                "allowsUpgradeOfLockdownPairings": false,
                "allowsSharingSensitiveInfo": false,
            ],
            "peerDeviceInfo": [
                "udid": info.udid,
                "deviceKVSIncludesSensitiveInfo": false,
                "identifier": info.identifier,
                "name": info.name,
                "model": info.model,
            ] as [String: Any],
        ] as [String: Any]]]] as [String: Any]])
    }

    /// Six messages, M1 to M6: the phone's come first.
    private func pairSetup(_ file: inout RpPairingFile, _ showPin: (String) async -> Void) async throws -> PeerDevice {
        _ = try await receive(state: 1)

        let pin = info.allowsPinlessPairing ? "000000" : String(format: "%06d", Int.random(in: 0..<1_000_000))
        let salt = Data.random(16)
        var srp: SrpServer
        repeat {
            srp = SrpServer(username: Self.username, password: Data(pin.utf8), salt: salt, secret: .random(32))
        } while srp.publicKey.count != Srp.group.byteCount
        await showPin(pin)
        try await send([TLV8Entry(.state, Data([2])), TLV8Entry(.salt, salt), TLV8Entry(.publicKey, srp.publicKey)])

        let m3 = try await receive(state: 3)
        let (callerKey, callerProof) = (m3.collect(.publicKey), m3.collect(.proof))
        guard !callerKey.isEmpty, !callerProof.isEmpty else { throw Failure("pair-setup M3 missing public key or proof") }
        let key, proof: Data
        do {
            (key, proof) = try srp.accept(callerKey, proof: callerProof)
        } catch {
            // 2: the code was wrong.
            try await send([TLV8Entry(.state, Data([4])), TLV8Entry(.errorResponse, Data([2]))])
            throw error
        }
        try await send([TLV8Entry(.state, Data([4])), TLV8Entry(.proof, proof)])

        let cipher = hkdf(key, salt: "Pair-Setup-Encrypt-Salt", info: "Pair-Setup-Encrypt-Info")
        let m5 = try await receive(state: 5)
        let peer = try PeerDevice(tlv: [TLV8Entry](tlv8: chachaOpen(m5.collect(.encryptedData), cipher, nonce: stepNonce("PS-Msg05"))))
        let own = try chachaSeal(identity(file, key).serialized(), cipher, nonce: stepNonce("PS-Msg06"))
        try await send([TLV8Entry(.encryptedData, own), TLV8Entry(.state, Data([6]))])

        file.altIrk = peer.altIrk
        return peer
    }

    /// Who we are, signed with the key that will let us in later.
    private func identity(_ file: RpPairingFile, _ key: Data) throws -> [TLV8Entry] {
        let name = Data(file.identifier.utf8)
        let signed = hkdf(key, salt: "Pair-Setup-Accessory-Sign-Salt", info: "Pair-Setup-Accessory-Sign-Info").withUnsafeBytes { Data($0) }
        let about: Opack = [
            "altIRK": .data(info.altIrk),
            "btAddr": "11:22:33:44:55:66",
            "mac": .data(Data([0x11, 0x22, 0x33, 0x44, 0x55, 0x66])),
            "remotepairing_serial_number": "AAAAAAAAAAAA",
            "accountID": .string(file.identifier),
            "remotepairing_udid": .string(info.udid),
            "model": .string(info.model),
            "name": .string(info.name),
        ]
        return try [
            TLV8Entry(.identifier, name),
            TLV8Entry(.publicKey, file.publicKey),
            TLV8Entry(.signature, file.privateKey.signature(for: signed + name + file.publicKey)),
            TLV8Entry(.info, about.encoded()),
        ]
    }

    private func sendPlain(_ value: [String: Any]) async throws {
        try await inner.sendPlain(value, sequenceNumber)
        sequenceNumber += 1
    }

    private func send(_ entries: [TLV8Entry]) async throws {
        try await sendPlain(["event": ["_0": ["pairingData": ["_0": [
            "data": entries.serialized().base64EncodedString(),
            "startNewSession": false,
            "kind": "setupManualPairing",
        ] as [String: Any]]]]])
    }

    private func receive(state expected: UInt8) async throws -> [TLV8Entry] {
        guard let data = try await dig(inner.receivePlain(), "event", "_0", "pairingData", "_0", "data") else {
            throw Failure("missing event._0.pairingData._0.data in device message")
        }
        guard let bytes = (data as? String).flatMap({ Data(base64Encoded: $0) }) else { throw Failure("failed to deserialize pairing data bytes") }
        let entries = try [TLV8Entry](tlv8: bytes)
        if entries.contains(.errorResponse) { throw Failure("device returned pairing error: \(Array(entries.collect(.errorResponse)))") }
        let state = entries.first { $0.type == .state }?.data.first
        guard state == expected else { throw Failure("unexpected pair-setup state: expected \(expected), got \(state.map(String.init) ?? "none")") }
        return entries
    }
}
