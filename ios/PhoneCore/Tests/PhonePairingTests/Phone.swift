import CryptoKit
import Foundation
import PhoneBytes
@testable import PhonePairing

/// The phone's side of everything here, as small as the tests can do with. That it is like the real one is checked against
/// the Rust code, see RustTests.swift.
struct Phone {
    var info: Opack = [
        "altIRK": .data(Data(repeating: 0xAB, count: 16)), "accountID": "test-account", "model": "iPhone18,1",
        "name": "Test phone", "remotepairing_udid": "00008110-001A2B3C00000000",
    ]

    // MARK: Being called: verify, and open a tunnel

    /// Lets in who has the key that belongs to `known`; answers a request for a listener with `port`. The secret that both have then.
    func answer(_ stream: ByteStream, known: RpPairingFile, port: UInt16) async throws -> Data {
        let socket = RpPairingSocket.newDevice(stream)
        let hello = try await socket.receivePlain()
        guard dig(hello, "request", "_0", "handshake", "_0", "hostOptions", "attemptPairVerify") as? Bool == true else { throw Failure("no handshake") }
        try await socket.sendPlain(["response": ["_1": ["handshake": ["_0": ["wireProtocolVersion": 26]]]]], 0)

        let first = try await entries(socket, "verifyManualPairing")
        let own = Curve25519.KeyAgreement.PrivateKey()
        let (caller, ownPublic) = (first.collect(.publicKey), own.publicKey.rawRepresentation)
        try await send(socket, [TLV8Entry(.state, Data([2])), TLV8Entry(.publicKey, ownPublic)], "verifyManualPairing", 1)

        let shared = try own.sharedSecretFromKeyAgreement(with: .init(rawRepresentation: caller)).withUnsafeBytes { Data($0) }
        let sealed = try await entries(socket, "verifyManualPairing").collect(.encryptedData)
        let shown = try [TLV8Entry](tlv8: chachaOpen(sealed, hkdf(shared, salt: "Pair-Verify-Encrypt-Salt", info: "Pair-Verify-Encrypt-Info"), nonce: stepNonce("PV-Msg03")))
        let isKnown = shown.collect(.identifier) == Data(known.identifier.utf8)
            && known.privateKey.publicKey.isValidSignature(shown.collect(.signature), for: caller + shown.collect(.identifier) + ownPublic)
        guard isKnown else {
            try await send(socket, [TLV8Entry(.state, Data([4])), TLV8Entry(.errorResponse, Data([2]))], "verifyManualPairing", 2)
            guard try await dig(socket.receivePlain(), "event", "_0", "pairVerifyFailed") != nil else { throw Failure("the caller did not say that it failed") }
            throw RemotePairingError.pairVerifyFailed
        }
        try await send(socket, [TLV8Entry(.state, Data([4]))], "verifyManualPairing", 2)

        let request = try await socket.receivePlain()
        guard let body = Data(base64Encoded: dig(request, "message", "streamEncrypted", "_0") as? String ?? "") else { throw Failure("not encrypted") }
        let plain = try JSONSerialization.jsonObject(with: chachaOpen(body, hkdf(shared, info: "ClientEncrypt-main"), nonce: Data(count: 12)))
        guard dig(plain, "request", "_0", "createListener", "key") as? String == shared.base64EncodedString() else { throw Failure("another key") }
        let answer = try json(["response": ["_1": ["createListener": ["port": Int(port)]]]])
        try await socket.sendEncrypted(chachaSeal(answer, hkdf(shared, info: "ServerEncrypt-main"), nonce: Data(count: 12)), 3)
        return shared
    }

    /// The other end of the tunnel, after its handshake.
    func answerTunnel(_ stream: ByteStream, key: Data, suite: CipherSuite = .aes256CbcSha384, inOneRecord: Bool = false, random: Data = .random(32)) async throws -> ByteStream {
        let tls = try await answerTls(stream, psk: key, suite: suite, inOneRecord: inOneRecord, random: random)
        guard try await tls.read(exactly: 8) == Data("CDTunnel".utf8) else { throw Failure("no CDTunnel") }
        let count = try await tls.read(exactly: 2).reduce(0) { $0 << 8 | Int($1) }
        let request = try await JSONSerialization.jsonObject(with: tls.read(exactly: count))
        guard dig(request, "type") as? String == "clientHandshakeRequest", dig(request, "mtu") as? Int == 16000 else { throw Failure("another request") }
        let answer = try json(["clientParameters": ["address": "fd00::2", "mtu": 1280, "netmask": "ffff::"], "serverAddress": "fd00::1", "serverRSDPort": 58783])
        try await tls.write(Data("CDTunnel".utf8) + Data(bigEndian: UInt16(answer.count)) + answer)
        return tls
    }

    func answerTls(_ stream: ByteStream, psk: Data, suite: CipherSuite, inOneRecord: Bool, random: Data) async throws -> TlsPskStream {
        let records = RecordReader(stream)
        func message(_ type: UInt8) async throws -> (whole: Data, body: Data) {
            guard let (_, whole) = try await records.next() else { throw Failure("closed") }
            var rest = whole
            guard let (found, body) = TlsPskStream.takeMessage(&rest), found == type, rest.isEmpty else { throw Failure("not message \(type)") }
            return (whole, body)
        }
        let hello = try await message(HandshakeType.clientHello)
        guard hello.body.dropFirst(35) == Data([0, 4, 0x00, 0xAF, 0x00, 0x8C, 1, 0]) else { throw Failure("another offer") }
        let answers = [
            TlsPskStream.message(HandshakeType.serverHello, Data([3, 3]) + random + [2, 9, 9] + Data(bigEndian: suite.rawValue) + [0]),
            TlsPskStream.message(12, Data([0, 0])), // a hint for the key, empty
            TlsPskStream.message(HandshakeType.serverHelloDone, Data()),
        ]
        for body in inOneRecord ? [answers.reduce(Data(), +)] : answers { try await stream.write(TlsPskStream.record(RecordType.handshake, body)) }

        let exchange = try await message(HandshakeType.clientKeyExchange)
        guard exchange.body == Data([0, 0]), try await records.next()?.type == RecordType.changeCipherSpec else { throw Failure("no change of cipher") }
        let keys = TlsKeys(suite, psk: psk, clientRandom: hello.body.subdata(in: 2..<34), serverRandom: random)
        var (reader, writer) = (keys.client, keys.server)
        var transcript = hello.whole + answers.reduce(Data(), +) + exchange.whole
        guard let (type, body) = try await records.next() else { throw Failure("closed") }
        let finished = try reader.open(type, body)
        guard finished == TlsPskStream.message(HandshakeType.finished, keys.finished("client", transcript)) else { throw Failure("another handshake") }
        transcript += finished
        try await stream.write(TlsPskStream.record(RecordType.changeCipherSpec, Data([1])))
        let own = TlsPskStream.message(HandshakeType.finished, keys.finished("server", transcript))
        try await stream.write(TlsPskStream.record(RecordType.handshake, writer.seal(RecordType.handshake, own)))
        return TlsPskStream(records, writer: writer, reader: reader)
    }

    // MARK: Calling: pair

    /// Pairs with who answers, and checks all that it shows. What it tells about itself.
    func pair(_ stream: ByteStream, code: () async -> String = { "000000" }) async throws -> (host: PeerDevice, handshake: Any, publicKey: Data) {
        let socket = RpPairingSocket(stream)
        try await socket.sendPlain(["request": ["_0": ["handshake": ["_0": ["hostOptions": ["attemptPairVerify": false], "wireProtocolVersion": 26] as [String: Any]]]]], 0)
        guard let handshake = try await dig(socket.receivePlain(), "response", "_1", "handshake", "_0") else { throw Failure("no handshake") }

        let kind = "setupManualPairing"
        try await send(socket, [TLV8Entry(.method, Data([0])), TLV8Entry(.state, Data([1]))], kind, 1)
        let m2 = try await entries(socket, kind)
        let srp = try await SrpClient(code: code(), salt: m2.collect(.salt), server: m2.collect(.publicKey), secret: .random(32))
        try await send(socket, [TLV8Entry(.state, Data([3])), TLV8Entry(.publicKey, srp.publicKey), TLV8Entry(.proof, srp.proof)], kind, 2)
        let m4 = try await entries(socket, kind)
        guard !m4.contains(.errorResponse), m4.collect(.proof) == srp.serverProof else { throw RemotePairingError.srpAuthFailed }

        let cipher = hkdf(srp.key, salt: "Pair-Setup-Encrypt-Salt", info: "Pair-Setup-Encrypt-Info")
        let about = try chachaSeal([TLV8Entry(.info, info.encoded())].serialized(), cipher, nonce: stepNonce("PS-Msg05"))
        try await send(socket, [TLV8Entry(.encryptedData, about), TLV8Entry(.state, Data([5]))], kind, 3)
        let m6 = try await entries(socket, kind)
        let host = try [TLV8Entry](tlv8: chachaOpen(m6.collect(.encryptedData), cipher, nonce: stepNonce("PS-Msg06")))
        let signed = hkdf(srp.key, salt: "Pair-Setup-Accessory-Sign-Salt", info: "Pair-Setup-Accessory-Sign-Info").withUnsafeBytes { Data($0) }
            + host.collect(.identifier) + host.collect(.publicKey)
        guard try Curve25519.Signing.PublicKey(rawRepresentation: host.collect(.publicKey)).isValidSignature(host.collect(.signature), for: signed) else {
            throw Failure("signed with another key")
        }
        return try (PeerDevice(tlv: host), handshake, host.collect(.publicKey))
    }

    private func send(_ socket: RpPairingSocket, _ entries: [TLV8Entry], _ kind: String, _ sequence: Int) async throws {
        let data: [String: Any] = ["data": entries.serialized().base64EncodedString(), "kind": kind, "startNewSession": false]
        try await socket.sendPlain(["event": ["_0": ["pairingData": ["_0": data]]]], sequence)
    }

    private func entries(_ socket: RpPairingSocket, _ kind: String) async throws -> [TLV8Entry] {
        let message = dig(try await socket.receivePlain(), "event", "_0", "pairingData", "_0")
        guard dig(message, "kind") as? String == kind, let data = Data(base64Encoded: dig(message, "data") as? String ?? "") else { throw Failure("not \(kind)") }
        return try [TLV8Entry](tlv8: data)
    }
}

/// Ported from idevice-srp 0.6.0, src/client.rs. Only the phone calls, so the app has no use for it.
struct SrpClient {
    let publicKey, key, proof, serverProof: Data

    init(code: String, salt: Data, server: Data, secret a: Data) throws {
        let (group, name) = (Srp.group, Data("Pair-Setup".utf8))
        guard let b = group.number(server) else { throw RemotePairingError.srpAuthFailed }
        publicKey = group.bytes(group.power(Srp.generator, a))
        let (x, u) = (Srp.secret(name, Data(code.utf8), salt), Srp.hash(publicKey, server))
        let base = group.minus(b, group.times(Srp.factor, group.power(Srp.generator, x)))
        // base ^ (a + u * x)
        key = Srp.hash(group.bytes(group.times(group.power(base, a), group.power(group.power(base, u), x))))
        proof = Srp.clientProof(publicKey, server, key, name, salt)
        serverProof = Srp.hash(publicKey, proof, key)
    }
}
