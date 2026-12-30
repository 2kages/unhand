import CryptoKit
import Foundation
import PhoneBytes
import Testing
@testable import PhonePairing

// What the Rust code made of fixed input: ios/core/examples/vectors_pairing.
private let vectors = try! JSONSerialization.jsonObject(with: Data(contentsOf: Bundle.module.url(forResource: "Vectors/pairing", withExtension: "json")!)) as! [String: Any]

private func at(_ name: String) -> [String: Any] { vectors[name] as! [String: Any] }
private func list(_ name: String) -> [[String: Any]] { vectors[name] as! [[String: Any]] }

extension Data {
    init(hex: Any?) {
        let digits = Array((hex as! String).utf8)
        self.init(stride(from: 0, to: digits.count, by: 2).map { UInt8(String(decoding: digits[$0..<$0 + 2], as: UTF8.self), radix: 16)! })
    }
}

@Test(arguments: [
    ("integers", [0, 39, 40, 255, 256, 65536, 4_294_967_295, 4_294_967_296, 18_446_744_073_709_551_615]),
    ("others", [true, false, .real(1.5), .real(0.1), ""]),
    ("strings", .array([32, 33, 255, 256].map { .string(String(repeating: "x", count: $0)) })),
    ("data", .array([32, 33, 255, 256].enumerated().map { .data(Data(repeating: UInt8($0 + 1), count: $1)) })),
    ("many", .array((0..<20).map { .integer($0) })),
    ("wide", .dictionary((0..<16).map { .init(key: "key\($0)", value: .integer($0)) })),
    ("nested", ["b": ["z": "1", "a": [1, "é"]], "a": [:]]),
] as [(String, Opack)])
func opackIsWrittenAndRead(name: String, value: Opack) throws {
    #expect(value.encoded() == Data(hex: at("opack")[name]))
    #expect(try Opack(decoding: Data(hex: at("opack")[name])) == value)
}

@Test func opackOfLongValues() throws {
    for (name, value) in [("longString", Opack.string(String(repeating: "x", count: 65536))), ("longData", .data(Data(repeating: 5, count: 65536)))] {
        #expect(value.encoded().prefix(8) == Data(hex: vectors[name]))
        #expect(try Opack(decoding: value.encoded()) == value)
    }
}

@Test func tlv() throws {
    let entries = [TLV8Entry(.state, Data([1])), TLV8Entry(.publicKey, Data(repeating: 9, count: 255)), TLV8Entry(.publicKey, Data(repeating: 8, count: 129)),
                   TLV8Entry(.separator, Data()), TLV8Entry(.appInfo, Data([5, 6]))]
    #expect(entries.serialized() == Data(hex: vectors["tlv"]))
    #expect(try [TLV8Entry](tlv8: Data(hex: vectors["tlv"])) == entries)
    #expect(entries.collect(.publicKey).count == 384)
    // What is too long for one goes into two.
    #expect([TLV8Entry(.publicKey, entries.collect(.publicKey))].serialized() == Array(entries[1...2]).serialized())
    #expect(throws: RemotePairingError.malformedTlv) { try [TLV8Entry](tlv8: Data([6, 2, 1])) }
    #expect(throws: RemotePairingError.unknownTlv(0x1E)) { try [TLV8Entry](tlv8: Data([0x1E, 0])) }
}

@Test func frames() async throws {
    func sent(_ make: (ByteStream) -> RpPairingSocket, _ send: (RpPairingSocket) async throws -> Void) async throws -> Data {
        let (a, b) = Pipe.pair()
        try await send(make(a))
        return try await b.read(upTo: 1 << 20)
    }
    let value: [String: Any] = ["event": ["_0": ["b/c": "é\n\"", "a": 1, "flag": true, "none": [String: Any]()] as [String: Any]]]
    let plain = Data(hex: at("frames")["plain"])
    #expect(try await sent(RpPairingSocket.init) { try await $0.sendPlain(value, 0) } == plain)
    #expect(try await sent(RpPairingSocket.init) { try await $0.sendEncrypted(Data(0...255), 12) } == Data(hex: at("frames")["encrypted"]))
    #expect(try await sent(RpPairingSocket.newDevice) { try await $0.sendPlain(["x": false], 3) } == Data(hex: at("frames")["device"]))

    let (a, b) = Pipe.pair()
    try await a.write(plain + Data(hex: at("frames")["encrypted"]))
    let socket = RpPairingSocket(b)
    #expect(try await socket.receivePlain() as? NSDictionary == value as NSDictionary)
    #expect(try await dig(socket.receivePlain(), "message", "streamEncrypted", "_0") as? String == Data(0...255).base64EncodedString())
}

@Test func srpWithFixedSecrets() throws {
    func bytes(_ name: String) -> Data { Data(hex: at("srp")[name]) }
    let server = SrpServer(username: Data("Pair-Setup".utf8), password: Data("000000".utf8), salt: bytes("salt"), secret: bytes("b"))
    #expect(server.publicKey == bytes("bPublic"))
    let (key, proof) = try server.accept(bytes("aPublic"), proof: bytes("clientProof"))
    #expect(key == bytes("key"))
    #expect(proof == bytes("serverProof"))

    let client = try SrpClient(code: "000000", salt: bytes("salt"), server: bytes("bPublic"), secret: bytes("a"))
    #expect(client.publicKey == bytes("aPublic"))
    #expect(client.proof == bytes("clientProof"))
    #expect(client.serverProof == bytes("serverProof"))

    // Keys that would let in somebody who does not know the code: 0 and the modulus. Too long, and a wrong proof.
    for bad in [Data(), Data(count: 384), Srp.prime, Data([1]) + Data(count: 384), bytes("aPublic")] {
        #expect(throws: RemotePairingError.srpAuthFailed) { try server.accept(bad, proof: Data(count: 64)) }
    }
}

@Test func countingModulo() {
    let group = Srp.group
    let top = group.minus(group.number(Data([0]))!, group.number(Data([1]))!) // n - 1
    #expect(group.bytes(group.plus(top, group.number(Data([1]))!)) == Data([0]))
    #expect(group.bytes(group.times(top, top)) == Data([1]))
    #expect(group.bytes(group.plus(top, top)) == group.bytes(group.minus(top, group.number(Data([1]))!)))
    #expect(group.bytes(group.power(group.number(Data([2]))!, Data([0, 10]))) == Data([4, 0]))
    #expect(group.bytes(group.power(top, Data())) == Data([1]))
    // Fermat: the modulus is prime.
    #expect(group.bytes(group.power(Srp.generator, group.bytes(top))) == Data([1]))
}

@Test func sameOnlyIfEveryByteIs() {
    let one = Data.random(64)
    #expect(one.isSame(as: Data(one)))
    #expect(!one.isSame(as: one.dropLast()))
    for i in one.indices {
        for bit in 0..<8 {
            var other = one
            other[i] ^= 1 << UInt8(bit)
            #expect(!one.isSame(as: other))
        }
    }
    #expect(!Data([1, 1]).isSame(as: Data([2, 2])))
}

@Test func derivedKeys() throws {
    let key = Data(hex: at("srp")["key"])
    for one in list("derived") {
        let made = hkdf(key, salt: one["salt"] as! String, info: one["info"] as! String)
        #expect(made.withUnsafeBytes { Data($0) } == Data(hex: one["key"]))
    }
    let sealed = at("sealed")
    let (step, nonce, plain) = (SymmetricKey(data: Data(hex: sealed["key"])), stepNonce(sealed["nonce"] as! String), Data((sealed["plain"] as! String).utf8))
    #expect(try chachaSeal(plain, step, nonce: nonce) == Data(hex: sealed["sealed"]))
    #expect(try chachaOpen(Data(hex: sealed["sealed"]), step, nonce: nonce) == plain)
    #expect(throws: RemotePairingError.chachaEncryption) { try chachaOpen(Data(count: 5), step, nonce: nonce) }
}

@Test func pairingFile() throws {
    let file = at("file")
    for (name, irk) in [("unpaired", nil), ("paired", Data(0..<16))] {
        let read = try RpPairingFile.fromBytes(Data((file[name] as! String).utf8))
        let again = try RpPairingFile.fromBytes(read.toBytes())
        for one in [read, again] {
            #expect(one.identifier == file["identifier"] as? String)
            #expect(one.publicKey == Data(hex: file["publicKey"]))
            #expect(one.privateKey.rawRepresentation == Data(hex: file["privateKey"]))
            #expect(one.altIrk == irk)
        }
        // CryptoKit signs differently each time, but each of them is good.
        #expect(read.privateKey.publicKey.isValidSignature(Data(hex: file["signature"]), for: Data("signed".utf8)))
    }
    #expect(RpPairingFile.generate("Unhand").identifier == file["identifier"] as? String)
    #expect(throws: (any Error).self) { try RpPairingFile.fromBytes(Data("no record".utf8)) }
    #expect(throws: (any Error).self) { try RpPairingFile.fromBytes(PropertyListSerialization.data(fromPropertyList: ["identifier": "x"], format: .xml, options: 0)) }
}

@Test func announcement() {
    let host = at("host")
    var info = PairableHostInfo.generate(host["name"] as! String, host["model"] as! String)
    #expect(info.altIrk.count == 16)
    info.altIrk = Data(hex: host["altIrk"])
    #expect(info.mdnsTxtRecords(host["service"] as! String) == host["txt"] as? [String: String])
    for one in list("authTags") {
        #expect(computeAuthTag(altIrk: info.altIrk, serviceIdentifier: one["id"] as! String) == Data(hex: one["tag"]))
    }
}

@Test func tlsKeysAndRecords() throws {
    for one in list("tls") {
        let suite = CipherSuite(rawValue: UInt16(one["suite"] as! Int))!
        let keys = TlsKeys(suite, psk: Data(hex: one["psk"]), clientRandom: Data(hex: one["clientRandom"]), serverRandom: Data(hex: one["serverRandom"]))
        #expect(keys.master == Data(hex: one["master"]))
        #expect(keys.client.macKey == Data(hex: one["clientMacKey"]))
        #expect(keys.server.macKey == Data(hex: one["serverMacKey"]))
        #expect(keys.client.key == Data(hex: one["clientKey"]))
        #expect(keys.server.key == Data(hex: one["serverKey"]))
        #expect(keys.finished("client", Data("transcript".utf8)) == Data(hex: one["clientFinished"]))
        #expect(keys.finished("server", Data("transcript".utf8)) == Data(hex: one["serverFinished"]))
        for record in one["records"] as! [[String: Any]] {
            let (type, sealed) = (UInt8(record["type"] as! Int), Data(hex: record["sealed"]))
            let plain = Data((0..<(record["size"] as! Int)).map { UInt8(truncatingIfNeeded: $0) })
            var cipher = keys.client
            cipher.sequence = UInt64(record["sequence"] as! Int)
            var other = cipher
            #expect(try cipher.seal(type, plain, iv: Data(sealed.prefix(16))) == sealed)
            #expect(try other.open(type, sealed) == plain)
            #expect(throws: Failure.self) { try other.open(type, sealed) } // it was the turn of the next one
            for bad in [Data(), sealed.prefix(16), sealed.dropLast(), sealed.prefix(15) + [sealed[15] ^ 1] + sealed.dropFirst(16)] {
                var fresh = keys.client
                fresh.sequence = cipher.sequence - 1
                #expect(throws: Failure.self) { try fresh.open(type, Data(bad)) }
            }
        }
    }
}

// MARK: The tests of the Rust code

private let record: Opack = [
    "altIRK": .data(Data([0xE9, 0xE8, 0x2D, 0xC0, 0x6A, 0x49, 0x79, 0x6B, 0x56, 0x6F, 0x54, 0x00, 0x19, 0xB1, 0xC7, 0x7B])),
    "btAddr": "11:22:33:44:55:66", "mac": .data(Data([0x11, 0x22, 0x33, 0x44, 0x55, 0x66])), "remotepairing_serial_number": "AAAAAAAAAAAA",
    "accountID": "lolsssss", "model": "computer-model", "name": "reeeee",
]
private let recordBytes = Data(hex: "e746616c7449524b80e9e82dc06a49796b566f540019b1c77b466274416464725131313a32323a33333a34343a35353a3636436d6163761122334455665b72656d6f746570616972696e675f73657269616c5f6e756d6265724c41414141414141414141414149" + "6163636f756e744944486c6f6c7373737373456d6f64656c4e636f6d70757465722d6d6f64656c446e616d6546726565656565")

@Test func t1() { #expect(record.encoded() == recordBytes) }
@Test func t2() throws { #expect(try Opack(decoding: recordBytes) == record) }

@Test func backReferencesResolveAgainstEarlierScalars() throws {
    #expect(try Opack(decoding: Data([0xE3, 0x41, 0x61, 0x41, 0x62, 0x41, 0x63, 0xE1, 0x41, 0x64, 0xA0, 0xA3, 0x01])) == ["a": "b", "c": ["d": "a"], "d": true])
    #expect(try Opack(decoding: Data([0xD3, 0x41, 0x61, 0xC1, 0, 0xC2, 0, 0])) == ["a", "a", "a"])
}

@Test func repeatedScalarsDoNotTakeASecondSlot() throws {
    #expect(try Opack(decoding: Data([0xD4, 0x41, 0x78, 0x41, 0x78, 0x41, 0x79, 0xA1])) == ["x", "x", "y", "y"])
}

@Test func badOpackIsAnError() {
    do { _ = try Opack(decoding: Data([0xD2, 0x41, 0x61, 0xA4])); Issue.record("read") } catch { #expect("\(error)".contains("out of range")) }
    // Cut short, more than there is, not a tag, no end, nested without end, more after it.
    for bad in ["", "44616200", "94ffffffffffffffff", "00", "ef", "df08", String(repeating: "d1", count: 100_000), "0808", "e10808", "41ff"] {
        #expect(throws: Failure.self) { try Opack(decoding: Data(hex: bad)) }
    }
}

@Test func parsesPairRecordInfoWithBackReferencedName() throws {
    let read = try Opack(decoding: Data(hex: [
        "e946616c7449524b80eb5231c54575ca469fd23ca59e2f080e5272656d6f746570616972696e675f65636964331c00853e36111200466274416464725133343a32623a36653a32323a36363a38615b72656d6f746570616972696e675f73657269616c5f",
        "6e756d6265724a52324351485133365936496163636f756e744944612439393031463534422d443336302d344544382d423444392d383043353535353135353337456d6f64656c486950616431362c335272656d6f746570616972696e675f7564696459",
        "30303030383133322d30303132313133363345383530303143446e616d65ab5b6c6173745365656e5769726550726f746f636f6c56657273696f6e22",
    ].joined()))
    #expect(read["model"]?.string == "iPad16,3")
    #expect(read["name"]?.string == "iPad16,3")
    #expect(read["remotepairing_udid"]?.string == "00008132-001211363E85001C")
    #expect(read["remotepairing_ecid"] == .integer(5_085_474_255_601_692))
    #expect(read["altIRK"]?.data?.count == 16)
    #expect(read["lastSeenWireProtocolVersion"] == .integer(26))
}

@Test func peerDevice() throws {
    let device = try PeerDevice(tlv: [TLV8Entry(.info, Phone().info.encoded())])
    #expect(device.accountId == "test-account")
    #expect(device.altIrk == Data(repeating: 0xAB, count: 16))
    #expect(device.model == "iPhone18,1")
    #expect(device.name == "Test phone")
    #expect(device.remotepairingUdid == "00008110-001A2B3C00000000")
    guard case .dictionary(let entries) = Phone().info else { return }
    for missing in entries.map(\.key) {
        do { _ = try PeerDevice(info: .dictionary(entries.filter { $0.key != missing })); Issue.record("read without \(missing)") } catch { #expect("\(error)".contains(missing)) }
    }
}

@Test func authTagOfARealDevice() {
    let irk = Data(base64Encoded: "Mgp6ZGPzXM2ku9br46vsiw==")!
    #expect(computeAuthTag(altIrk: irk, serviceIdentifier: "2BE6E510-0325-4365-923E-B14C6F57DB3A").base64EncodedString() == "kXjlTr2l")
}
