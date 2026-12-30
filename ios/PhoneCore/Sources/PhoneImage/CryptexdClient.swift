// Ported from idevice 0.1.69, src/services/cryptexd.rs, Copyright (c) 2026 Jackson Coxson, MIT
// (ios/licenses/idevice-MIT.txt).
import Foundation
import PhoneBytes
import PhoneXPC
import struct PhoneXPC.XPCDictionary // the Mac's own XPC has one too

/// The phone's service that installs signed images. It answers one call and closes the connection.
struct CryptexdClient {
    static let service = "com.apple.security.cryptexd.remote"
    private let xpc: RemoteXpcClient

    static func connect(_ phone: some Services) async throws -> CryptexdClient {
        let client = try await CryptexdClient(xpc: RemoteXpcClient(phone.open(service)))
        try await client.xpc.doHandshake()
        return client
    }

    /// Which phone it is: `img4_chip_chip`, `img4_chip_ecid` and more, by the names that cryptexd has for them.
    func readPersonalizationIdentifiers() async throws -> XPCObject {
        guard let chip = try await invoke("read-personalization-id"), chip.asDictionary != nil else { throw missing("argv") }
        return chip
    }

    /// The names of the images that are there.
    func copyInstalled() async throws -> [String] {
        let all = try await invoke("copy-installed")?["remote-cryptex-array"]?.asArray ?? []
        return all.compactMap { $0["remote-cryptex-version"]?.asString == nil ? nil : $0["remote-cryptex-identifier"]?.asString }
    }

    /// The number that the signature must hold. `domain`: what the image's manifest calls `Cryptex1,NonceDomain`.
    func cryptexNonce(_ domain: UInt64) async throws -> Data {
        guard let nonce = try await invoke("get-nonce", ["nonce-domain-handle": .uint64(domain)])?["nonce"]?.asData else { throw missing("nonce") }
        return try unwrapNonce(nonce)
    }

    /// `ticket`: Apple's signature. The files are announced in the request and then sent each on its own stream; the answer
    /// comes when the phone has them all.
    func install(_ assets: Cryptex1Assets, ticket: Data) async throws {
        let files = [("image", assets.image), ("trustcache", assets.trustcache), ("im4m", ticket), ("info", assets.info), ("volumehash", assets.volumehash)]
        // The values that Xcode sends.
        var order: XPCDictionary = [
            "auth": .uint64(0),
            "client-version": .uint64(3),
            "cryptex1-properties": .dictionary(try assets.cryptex1Properties()),
            "image-type-index": .int64(10),
            "nonce-persistence": .uint64(1),
            "persistence": .uint64(2),
        ]
        for (id, (name, data)) in zip(UInt64(1)..., files) { order[name] = .fileTransfer(msgId: id, data: ["s": .uint64(UInt64(data.count))]) }
        try await invoke("install", order) {
            for (id, (_, data)) in zip(UInt64(1)..., files) { try await xpc.sendFileTransfer(id, data) }
        }
    }

    /// Sends a call, and what goes `after` it. Gives back what the answer holds.
    @discardableResult
    private func invoke(_ routine: String, _ argv: XPCDictionary = [:], after: () async throws -> Void = {}) async throws -> XPCObject? {
        defer { xpc.close() }
        try await xpc.sendObject(["routine": .string(routine), "argv": .dictionary(argv)], expectReply: true)
        try await after()
        return try unwrapReply(routine, await xpc.recv())
    }
}

private func missing(_ field: String) -> Failure { Failure("cryptexd reply missing required field `\(field)`") }

/// What the answer holds under "argv", or why the phone refused.
private func unwrapReply(_ routine: String, _ reply: XPCObject) throws -> XPCObject? {
    guard reply.asDictionary != nil else { throw missing("(root)") }
    if let error = reply["cferr"], error.asDictionary != nil {
        let why = error["cferr_userinfo"]?["NSLocalizedDescription"]?.asString ?? error.description
        throw Failure("cryptexd routine `\(routine)` failed: \(why) (\(error["cferr_domain"]?.asString ?? "?"): \(error["cferr_code"]?.asSignedInteger ?? 0))")
    }
    // An answer to "read-personalization-id" has no "error".
    if let error = reply["error"]?.asSignedInteger, error != 0 { throw Failure("cryptexd routine `\(routine)` failed: \(describeErrno(error))") }
    return reply["argv"]
}

/// cryptexd puts two bytes before a nonce, and its length into the last four, little end first.
func unwrapNonce(_ blob: Data) throws -> Data {
    let count = blob.suffix(4).reversed().reduce(0) { $0 << 8 | Int($1) }
    guard blob.count >= 6, 2 + count <= blob.count else { throw Failure("cryptexd returned a malformed \(blob.count)-byte nonce structure") }
    return Data(blob.dropFirst(2).prefix(count))
}
