// Ported from idevice 0.1.69, src/remote_pairing/tlv.rs, Copyright (c) 2026 Jackson Coxson, MIT (ios/licenses/idevice-MIT.txt).
import Foundation

enum PairingDataComponentType: UInt8 {
    case method = 0x00, identifier, salt, publicKey, proof, encryptedData, state, errorResponse, retryDelay, certificate
    case signature = 0x0A, permissions, fragmentData, fragmentLast, sessionId, ttl
    case extraData = 0x10, info, acl, flags, validationData, mfiAuthToken, mfiProductType, serialNumber, mfiAuthTokenUuid, appFlags
    case ownershipProof = 0x1A, setupCodeType, productionData, appInfo
    case separator = 0xFF
}

/// A type, a length and that many bytes. The messages of pairing are lists of these.
struct TLV8Entry: Equatable {
    let type: PairingDataComponentType
    let data: Data

    init(_ type: PairingDataComponentType, _ data: Data) { (self.type, self.data) = (type, data) }
}

extension [TLV8Entry] {
    /// All parts of that type, put together.
    func collect(_ type: PairingDataComponentType) -> Data { filter { $0.type == type }.reduce(into: Data()) { $0 += $1.data } }

    func contains(_ type: PairingDataComponentType) -> Bool { contains { $0.type == type } }

    /// The length has one byte, so what is longer goes out in several parts.
    func serialized() -> Data {
        var out = Data()
        for entry in self {
            var rest = entry.data[...]
            repeat {
                let part = rest.prefix(255)
                out += [entry.type.rawValue, UInt8(part.count)]
                out += part
                rest = rest.dropFirst(part.count)
            } while !rest.isEmpty
        }
        return out
    }

    init(tlv8 input: Data) throws {
        self = []
        var rest = input[...]
        while rest.count >= 2 {
            let (type, length) = (rest[rest.startIndex], Int(rest[rest.startIndex + 1]))
            rest = rest.dropFirst(2)
            guard rest.count >= length else { throw RemotePairingError.malformedTlv }
            guard let known = PairingDataComponentType(rawValue: type) else { throw RemotePairingError.unknownTlv(type) }
            append(TLV8Entry(known, Data(rest.prefix(length))))
            rest = rest.dropFirst(length)
        }
    }
}
