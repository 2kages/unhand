// Ported from idevice 0.1.69, src/services/cryptexd/assets.rs, Copyright (c) 2026 Jackson Coxson, MIT
// (ios/licenses/idevice-MIT.txt).
import Foundation
import PhoneBytes
import PhoneXPC
import struct PhoneXPC.XPCDictionary // the Mac's own XPC has one too

/// The developer image's files, and the part of its manifest that they come from.
struct Cryptex1Assets: @unchecked Sendable {
    let image, trustcache, info, volumehash: Data
    let buildIdentity: Dictionary

    /// `folder`: `BuildManifest.plist` and the four files it names.
    static func load(_ folder: URL) throws -> Cryptex1Assets {
        /// Mapped: the image has 20 MB, and an extension may use 50 in all.
        func read(_ path: String) throws -> Data {
            let file = folder.appending(path: path)
            do { return try Data(contentsOf: file, options: .mappedIfSafe) } catch {
                throw Failure("developer disk image bundle is unusable: cannot read \(path): \(error.localizedDescription)")
            }
        }
        let identity = try selectCryptexBuildIdentity(dictionary(read("BuildManifest.plist")))
        func payload(_ key: String) throws -> Data {
            let part = (identity["Manifest"] as? Dictionary)?[key] as? Dictionary
            guard let path = (part?["Info"] as? Dictionary)?["Path"] as? String else {
                throw Failure("developer disk image bundle is unusable: build manifest has no path for \(key)")
            }
            return try read(path)
        }
        return try Cryptex1Assets(
            image: payload("Cryptex1,GenericDmg"), trustcache: payload("Cryptex1,GenericTrustCache"),
            info: payload("Cryptex1,CryptexInfoPlist"), volumehash: payload("Cryptex1,GenericVolume"), buildIdentity: identity)
    }

    /// Which of the phone's nonces the signature must hold.
    func nonceDomain() throws -> UInt64 { try number("Cryptex1,NonceDomain") }

    /// What cryptexd wants to know about the image. It refuses a signed number for these two.
    func cryptex1Properties() throws -> XPCDictionary {
        try [
            "Cryptex1,UseProductClass": value("Cryptex1,UseProductClass"),
            "MountedCryptex": false,
            "Cryptex1,SubType": .uint64(number("Cryptex1,SubType")),
            "Cryptex1,NonceDomain": .uint64(number("Cryptex1,NonceDomain")),
            "Cryptex1,Version": value("Cryptex1,Version"),
            "Cryptex1,PreauthVersion": value("Cryptex1,PreauthorizationVersion"),
        ]
    }

    private func number(_ key: String) throws -> UInt64 {
        guard let number = unsigned(buildIdentity[key]) else {
            throw Failure("developer disk image bundle is unusable: build identity has no unsigned \(key)")
        }
        return number
    }

    private func value(_ key: String) throws -> XPCObject {
        let value = buildIdentity[key]
        if let text = value as? String { return .string(text) }
        if let yes = boolean(value) { return .bool(yes) }
        throw Failure("developer disk image bundle is unusable: build identity has no \(key)")
    }
}
