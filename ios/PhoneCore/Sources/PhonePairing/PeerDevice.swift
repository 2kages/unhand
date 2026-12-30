// Ported from idevice 0.1.69, src/remote_pairing/peer_device.rs, Copyright (c) 2026 Jackson Coxson, MIT (ios/licenses/idevice-MIT.txt).
import Foundation
import PhoneBytes

/// What the other side told about itself while pairing.
public struct PeerDevice: Equatable, Sendable {
    public let accountId: String
    /// 16 bytes, by which its announcements on the network are told from others'.
    public let altIrk: Data
    public let model: String
    public let name: String
    public let remotepairingUdid: String

    init(info: Opack) throws {
        func text(_ key: String) throws -> String {
            guard let value = info[key]?.string else { throw Failure("missing string field `\(key)` in peer device info") }
            return value
        }
        guard let irk = info["altIRK"]?.data else { throw Failure("missing data field `altIRK` in peer device info") }
        guard irk.count == 16 else { throw Failure("invalid altIRK length in peer device info: expected 16 bytes, got \(irk.count)") }
        altIrk = irk
        accountId = try text("accountID")
        model = try text("model")
        name = try text("name")
        remotepairingUdid = try text("remotepairing_udid")
    }

    init(tlv: [TLV8Entry]) throws {
        guard !tlv.contains(.errorResponse) else { throw Failure("TLV error response in pair record save") }
        let info = tlv.collect(.info)
        guard !info.isEmpty else { throw Failure("missing info payload in pair record response") }
        try self.init(info: Opack(decoding: info))
    }
}

/// The `authTag` of an announcement: by it, who has the `altIrk` (16 bytes) of a device knows that device.
func computeAuthTag(altIrk: Data, serviceIdentifier: String) -> Data {
    Data(Data(littleEndian: sipHash24(key: altIrk, Data(serviceIdentifier.utf8))).prefix(6).reversed())
}

/// SipHash-2-4. Swift's own `Hasher` is another variant, with a key that changes at every start.
func sipHash24(key: Data, _ message: Data) -> UInt64 {
    func word(_ bytes: Data) -> UInt64 { bytes.reversed().reduce(0) { $0 << 8 | UInt64($1) } }
    let (k0, k1) = (word(key.prefix(8)), word(key.dropFirst(8).prefix(8)))
    var (a, b, c, d) = (k0 ^ 0x736F_6D65_7073_6575, k1 ^ 0x646F_7261_6E64_6F6D, k0 ^ 0x6C79_6765_6E65_7261, k1 ^ 0x7465_6462_7974_6573)
    func turn(_ x: UInt64, _ by: UInt64) -> UInt64 { x << by | x >> (64 - by) }
    func rounds(_ count: Int) {
        for _ in 0..<count {
            a &+= b; b = turn(b, 13) ^ a; a = turn(a, 32)
            c &+= d; d = turn(d, 16) ^ c
            a &+= d; d = turn(d, 21) ^ a
            c &+= b; b = turn(b, 17) ^ c; c = turn(c, 32)
        }
    }
    func mix(_ m: UInt64) { d ^= m; rounds(2); a ^= m }
    var rest = message[...]
    while rest.count >= 8 {
        mix(word(rest.prefix(8)))
        rest = rest.dropFirst(8)
    }
    mix(word(rest) | UInt64(truncatingIfNeeded: message.count) << 56)
    c ^= 0xFF
    rounds(4)
    return a ^ b ^ c ^ d
}
