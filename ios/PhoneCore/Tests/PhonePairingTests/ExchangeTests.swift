import Foundation
import PhoneBytes
import Testing
@testable import PhonePairing

/// The app's way in, as `ios/core/src/link.rs` goes it. `phone`: the port it gave, and the tunnel's other end.
private func enter(_ file: RpPairingFile, known: RpPairingFile) async throws -> (port: UInt16, key: Data, phoneKey: Data) {
    let (ours, theirs) = Pipe.pair()
    async let answered = Phone().answer(theirs, known: known, port: 50123)
    let client = RemotePairingClient(RpPairingSocket(ours), "Unhand")
    defer { client.close() }
    try await client.attemptPairVerify()
    do { try await client.validatePairing(file) } catch {
        _ = try? await answered
        throw error
    }
    let port = try await client.createTcpListener()
    return try await (port, client.encryptionKey, answered)
}

@Test func verifiesAndAsksForAListener() async throws {
    let file = RpPairingFile.generate("Unhand")
    let (port, key, phoneKey) = try await enter(file, known: file)
    #expect(port == 50123)
    #expect(key == phoneKey && key.count == 32)
}

@Test func aPairingThePhoneNoLongerKnows() async throws {
    let error = await #expect(throws: RemotePairingError.self) { _ = try await enter(.generate("Unhand"), known: .generate("Unhand")) }
    #expect(error == .pairVerifyFailed)
}

@Test func otherErrorsSayNothingAboutThePairing() async throws {
    for (answer, expected) in [
        (["event": ["_0": ["pairingRejectedWithError": ["wrappedError": ["userInfo": ["NSLocalizedDescription": "busy"]]]]]] as [String: Any], "Pairing rejected: busy"),
        (["event": [:] as [String: Any]], "missing event._0 in pairing data response"),
    ] {
        let (ours, theirs) = Pipe.pair()
        try await RpPairingSocket.newDevice(theirs).sendPlain(answer, 0)
        do { try await RemotePairingClient(RpPairingSocket(ours), "Unhand").validatePairing(.generate("x")); Issue.record("verified") } catch { #expect("\(error)" == expected) }
        ours.close()
    }
    let (ours, theirs) = Pipe.pair()
    try await theirs.write(Data("HTTP/1.1 400 Bad Request\r\n\r\n".utf8))
    await #expect(throws: Failure.self) { try await RemotePairingClient(RpPairingSocket(ours), "Unhand").attemptPairVerify() }
}

@Test func aPhonePairsAndIsLetInAfterwards() async throws {
    var info = PairableHostInfo.generate("Unhand", "Mac17,7")
    info.allowsPinlessPairing = true
    var file = RpPairingFile.generate("Unhand")
    let (ours, theirs) = Pipe.pair()
    async let paired = Phone().pair(theirs)
    let peer = try await PairableHost(.newDevice(ours), info).accept(&file)
    let (host, handshake, publicKey) = try await paired
    #expect(peer.name == "Test phone")
    #expect(file.altIrk == peer.altIrk)
    #expect(host.name == "Unhand" && host.model == "Mac17,7" && host.altIrk == info.altIrk && host.accountId == file.identifier)
    #expect(publicKey == file.publicKey)
    #expect(dig(handshake, "deviceOptions", "allowsPinlessPairing") as? Bool == true)
    #expect(dig(handshake, "wireProtocolVersion") as? Int == 26)

    let kept = try RpPairingFile.fromBytes(file.toBytes())
    #expect(try await enter(kept, known: file).port == 50123)
}

@Test(arguments: [true, false])
func pairsWithACodeOnlyIfItIsRight(isRight: Bool) async throws {
    var file = RpPairingFile.generate("Unhand")
    let (ours, theirs) = Pipe.pair()
    let (codes, shown) = AsyncStream<String>.makeStream()
    let phone = Task {
        try await Phone().pair(theirs) {
            let code = await codes.first { _ in true }!
            return isRight ? code : code == "123456" ? "654321" : "123456"
        }
    }
    let host = PairableHost(.newDevice(ours), .generate("Unhand", "Mac17,7"))
    if isRight {
        let peer = try await host.accept(&file) { shown.yield($0) }
        #expect(try await phone.value.host.accountId == file.identifier)
        #expect(file.altIrk == peer.altIrk)
    } else {
        await #expect(throws: RemotePairingError.srpAuthFailed) { try await host.accept(&file) { shown.yield($0) } }
        await #expect(throws: RemotePairingError.srpAuthFailed) { _ = try await phone.value }
        #expect(file.altIrk == nil)
    }
}

@Test(arguments: CipherSuite.allCases, [true, false])
func tunnelCarriesPackets(suite: CipherSuite, inOneRecord: Bool) async throws {
    let (ours, theirs) = Pipe.pair()
    let key = Data.random(32)
    // The server's random holds what looks like the end of its messages. The Rust code would stop there.
    async let answered = Phone().answerTunnel(theirs, key: key, suite: suite, inOneRecord: inOneRecord, random: Data([14, 0, 0, 0]) + .random(28))
    let tunnel = try await connectTlsPskTunnelNative(stream: ours, key: key)
    let phone = try await answered
    #expect(tunnel.info == TunnelInfo(clientAddress: "fd00::2", serverAddress: "fd00::1", mtu: 1280, serverRsdPort: 58783))

    let packets = Data((0..<100_000).map { UInt8(truncatingIfNeeded: $0 * 7) })
    async let there: Void = tunnel.stream.write(packets)
    async let back: Void = phone.write(packets)
    #expect(try await phone.read(exactly: packets.count) == packets)
    #expect(try await tunnel.stream.read(exactly: packets.count) == packets)
    _ = try await (there, back)
    phone.close()
    #expect(try await tunnel.stream.read(upTo: 1).isEmpty)
}

@Test func tunnelWithAnotherKeyFails() async throws {
    let (ours, theirs) = Pipe.pair()
    let phone = Task {
        defer { theirs.close() }
        _ = try await Phone().answerTunnel(theirs, key: Data(count: 32))
    }
    await #expect(throws: Failure.self) { _ = try await connectTlsPskTunnelNative(stream: ours, key: Data(repeating: 1, count: 32)) }
    await #expect(throws: Failure.self) { try await phone.value }
    await #expect(throws: Failure.self) { try await ours.write(Data([1])) } // closed
}

@Test func anAlertInTheHandshakeIsSaid() async throws {
    let (ours, theirs) = Pipe.pair()
    try await theirs.write(TlsPskStream.record(RecordType.alert, Data([2, 40])))
    do { _ = try await connectTlsPskTunnelNative(stream: ours, key: Data(count: 32)); Issue.record("opened") } catch { #expect("\(error)" == "TLS Alert: level=2 desc=40") }
}

@Test func recordsInPieces() async throws {
    let (ours, theirs) = Pipe.pair()
    let keys = TlsKeys(.aes256CbcSha384, psk: Data(count: 32), clientRandom: Data(count: 32), serverRandom: Data(count: 32))
    let stream = TlsPskStream(RecordReader(ours), writer: keys.client, reader: keys.server)
    var phone = keys.server
    func sealed(_ type: UInt8, _ plain: Data) throws -> Data { try TlsPskStream.record(type, phone.seal(type, plain)) }

    // A read that is given up must not lose the part of a record that it had.
    let first = try sealed(RecordType.applicationData, Data([1, 2, 3]))
    try await theirs.write(first.prefix(20))
    await #expect(throws: (any Error).self) { try await within("read", 0.1) { try await stream.read(upTo: 10) } }
    // An empty record is not the end.
    try await theirs.write(first.dropFirst(20) + sealed(RecordType.applicationData, Data()) + sealed(RecordType.applicationData, Data([4])))
    #expect(try await stream.read(upTo: 2) == Data([1, 2]))
    #expect(try await stream.read(exactly: 2) == Data([3, 4]))
    // The phone says that it ends, in a record of its own.
    try await theirs.write(sealed(RecordType.alert, Data([1, 0])))
    #expect(try await stream.read(upTo: 10).isEmpty)
    #expect(try await stream.read(upTo: 10).isEmpty)
}
