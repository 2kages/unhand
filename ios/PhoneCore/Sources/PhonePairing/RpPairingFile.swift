// Ported from idevice 0.1.69, src/remote_pairing/rp_pairing_file.rs, Copyright (c) 2026 Jackson Coxson, MIT (ios/licenses/idevice-MIT.txt).
import CryptoKit
import Foundation
import PhoneBytes

/// The record of a pairing. Whoever has it is let into the phone.
public struct RpPairingFile: Sendable {
    let privateKey: Curve25519.Signing.PrivateKey
    /// Our name in this pairing: always the same for the same `sendingHost`.
    public let identifier: String
    /// By this the paired device's announcements are known. Set by pairing.
    public internal(set) var altIrk: Data?

    var publicKey: Data { privateKey.publicKey.rawRepresentation }

    /// A new key. Not paired with anything yet.
    public static func generate(_ sendingHost: String) -> RpPairingFile {
        RpPairingFile(privateKey: Curve25519.Signing.PrivateKey(), identifier: uuid3(sendingHost), altIrk: nil)
    }

    public func toBytes() throws -> Data {
        var record: [String: Any] = ["public_key": publicKey, "private_key": privateKey.rawRepresentation, "identifier": identifier]
        record["alt_irk"] = altIrk
        return try PropertyListSerialization.data(fromPropertyList: record, format: .xml, options: 0)
    }

    /// Also reads the records that the Rust core made.
    public static func fromBytes(_ bytes: Data) throws -> RpPairingFile {
        let record = try PropertyListSerialization.propertyList(from: bytes, format: nil) as? [String: Any]
        guard (record?["public_key"] as? Data)?.count == 32 else { throw Failure("missing field public_key") }
        guard let key = record?["private_key"] as? Data, let privateKey = try? Curve25519.Signing.PrivateKey(rawRepresentation: key) else {
            throw Failure("missing field private_key")
        }
        guard let identifier = record?["identifier"] as? String else { throw Failure("missing field identifier") }
        return RpPairingFile(privateKey: privateKey, identifier: identifier, altIrk: record?["alt_irk"] as? Data)
    }
}

/// The UUID, version 3, of a name in the DNS namespace.
private func uuid3(_ name: String) -> String {
    let dns: [UInt8] = [0x6B, 0xA7, 0xB8, 0x10, 0x9D, 0xAD, 0x11, 0xD1, 0x80, 0xB4, 0x00, 0xC0, 0x4F, 0xD4, 0x30, 0xC8]
    var b = Array(Insecure.MD5.hash(data: Data(dns) + Data(name.utf8)))
    b[6] = b[6] & 0x0F | 0x30
    b[8] = b[8] & 0x3F | 0x80
    return NSUUID(uuidBytes: b).uuidString.lowercased()
}
