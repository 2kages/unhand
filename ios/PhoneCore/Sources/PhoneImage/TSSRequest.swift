// Ported from idevice 0.1.69, src/tss.rs, Copyright (c) 2026 Jackson Coxson, MIT (ios/licenses/idevice-MIT.txt).
import Foundation
import PhoneBytes
import PhoneXPC

/// What to ask of Apple's signing server.
struct TSSRequest {
    private(set) var tags: Dictionary

    init(uuid: UUID = UUID()) {
        tags = ["@HostPlatformInfo": "mac", "@VersionInfo": "libauthinstall-1033.0.2", "@UUID": uuid.uuidString]
    }

    /// - `identity`: the part of the image's manifest that is about the cryptex.
    /// - `chip`: which phone it is, as cryptexd tells it.
    /// - `nonce`: the phone's own, for the identity's domain. The signature is good for no other.
    mutating func addCryptex1Tags(_ identity: Dictionary, chip: XPCObject, nonce: Data) throws {
        func required(_ key: String) throws -> Any {
            guard let value = identity[key] else { throw Failure("cryptex identity is missing \(key)") }
            return value
        }
        /// The manifest has numbers as such or as text, "0x…" for hexadecimal ones.
        func number(_ key: String) throws -> UInt64 {
            let value = try required(key)
            if let text = value as? String {
                var digits = Substring(text)
                while digits.hasPrefix("0x") { digits = digits.dropFirst(2) }
                guard let number = UInt64(digits, radix: digits.count == text.count ? 10 : 16) else { throw Failure("\(key) is not a number: \(text)") }
                return number
            }
            guard let number = unsigned(value) else { throw Failure("\(key) is not an unsigned integer") }
            return number
        }

        tags["@Cryptex1,Ticket"] = true
        for key in ["Cryptex1,ChipID", "Cryptex1,ProductClass"] { tags[key] = try number(key) }
        for key in ["Cryptex1,Type", "Cryptex1,SubType", "Cryptex1,UseProductClass", "Cryptex1,NonceDomain", "Cryptex1,Version", "Cryptex1,PreauthorizationVersion"] {
            tags[key] = try required(key)
        }
        tags["Cryptex1,Nonce"] = nonce
        // Some versions of iOS tell it as a number.
        guard let production = chip["img4_chip_cpro"]?.asBoolean ?? chip["img4_chip_cpro"]?.asUnsignedInteger.map({ $0 != 0 }) else {
            throw Failure("img4_chip_cpro is not a boolean")
        }
        tags["Cryptex1,ProductionMode"] = production
        tags["Cryptex1,UDID"] = try cryptex1Udid(chip)
        tags["Cryptex1,UniqueTagList"] = Data()

        guard let parts = identity["Manifest"] as? Dictionary else { throw Failure("cryptex identity is missing Manifest") }
        for (key, part) in parts where key.hasPrefix("Cryptex1,") {
            guard let part = part as? Dictionary, boolean((part["Info"] as? Dictionary)?["Personalize"]) == true else { continue }
            guard let digest = part["Digest"] else { throw Failure("\(key) has no Digest") }
            tags[key] = ["Digest": digest]
        }
    }
}

/// The phone, as the signature names it: the numbers of its kind of chip and of this one, big end first.
func cryptex1Udid(_ chip: XPCObject) throws -> Data {
    try ["img4_chip_chip", "img4_chip_ecid"].reduce(into: Data()) { udid, key in
        guard let number = chip[key]?.asUnsignedInteger else { throw Failure("chip instance is missing an unsigned \(key)") }
        withUnsafeBytes(of: number.bigEndian) { udid.append(contentsOf: $0) }
    }
}

/// The one part of the image's manifest that is about a cryptex, which is how iOS 27 takes the image.
func selectCryptexBuildIdentity(_ manifest: Dictionary) throws -> Dictionary {
    let all = manifest["BuildIdentities"] as? [Any] ?? []
    guard let found = all.lazy.compactMap({ $0 as? Dictionary }).first(where: {
        (($0["Info"] as? Dictionary)?["Variant"] as? String)?.hasSuffix("Developer Disk Image Cryptex") == true
    }) else { throw Failure("bad build manifest") }
    return found
}
