import CryptoKit
import Foundation
import PhoneBytes
import PhoneXPC
import Testing
import class PhoneBytes.Pipe // Foundation has one too
import struct PhoneXPC.XPCDictionary
@testable import PhoneImage

/// The phone's end, as in the Rust example: says hello, takes what is sent, and gives the next answer when a call is there with
/// all its files.
final class Cryptexd: ImagePhone, @unchecked Sendable {
    private let lock = NSLock()
    private var answers: [Data]
    private var checks: [String?]
    private var listening: [Task<Data, Never>] = []

    /// `checks`: what is wrong at each look at the phone, nil for nothing. The last one stays.
    init(_ answers: [Data], checks: [String?] = [nil]) { (self.answers, self.checks) = (answers, checks) }

    func check() async throws {
        let wrong = lock.withLock { checks.count > 1 ? checks.removeFirst() : checks[0] }
        if let wrong { throw Failure(wrong) }
    }

    func open(_ service: String) async throws -> ByteStream {
        guard service == "com.apple.security.cryptexd.remote" else { throw Failure("no \(service)") }
        let (ours, theirs) = Pipe.pair()
        lock.withLock {
            let answer = answers.isEmpty ? Data() : answers.removeFirst()
            listening.append(Task { await Self.serve(theirs, answer) })
        }
        return ours
    }

    /// All that was sent, by connection. Waits until they are closed.
    func sent() async -> [Data] {
        var all: [Data] = []
        for one in lock.withLock({ listening }) { all.append(await one.value) }
        return all
    }

    private static func serve(_ line: Pipe, _ answer: Data) async -> Data {
        try? await line.write(vectors.hello)
        guard var all = try? await line.read(exactly: 24) else { return Data() }
        var files = false
        while let head = try? await line.read(exactly: 9) {
            let body = (try? await line.read(exactly: head.prefix(3).reduce(0) { $0 << 8 | Int($1) })) ?? Data()
            all += head + body
            guard head[3] == 0 else { continue }
            var whole = head[4] == 1 && head[8] == 13 // the end of the last file
            if head[8] == 1, body.count >= 24, body[6] & 1 != 0 { // a message that wants an answer
                files = body.range(of: Data("install\0".utf8)) != nil
                whole = !files
            }
            if whole { try? await line.write(answer) }
        }
        return all
    }
}

/// Without what only says that the phone's frames were taken, which may come at any point.
private func withoutReceipts(_ sent: Data) -> Data {
    var (out, at, windows) = (Data(sent.prefix(24)), 24, 0)
    while at < sent.count {
        let one = sent[at..<at + 9 + sent[at..<at + 3].reduce(0) { $0 << 8 | Int($1) }]
        at = one.endIndex
        if one[one.startIndex + 3] == 4, one[one.startIndex + 4] == 1 { continue }
        if one[one.startIndex + 3] == 8 {
            windows += 1
            if windows > 1 { continue }
        }
        out += one
    }
    return out
}

private func assets(image: Int) throws -> Cryptex1Assets {
    try Cryptex1Assets(
        image: Data((0..<image).map { UInt8($0 % 251) }), trustcache: Data(repeating: 2, count: 1983), info: Data(repeating: 3, count: 428),
        volumehash: Data(repeating: 4, count: 229), buildIdentity: dictionary(Data(vectors.identity.utf8)))
}

private func answer(_ name: String) -> Data { vectors.exchanges.first { $0.name == name }!.answer }

@Suite struct CryptexdTests {
    @Test(arguments: vectors.exchanges) func talksAsTheRustCodeDoes(_ one: Vectors.Exchange) async throws {
        let phone = Cryptexd([one.answer])
        let client = try await CryptexdClient.connect(phone)
        var got: Vectors.Told?
        let failure = await why {
            switch one.name.prefix(while: { $0 != "," }) {
            case "chip": got = try await .text(canonical(client.readPersonalizationIdentifiers()))
            case "installed": got = try await .list(client.copyInstalled())
            case "nonce": got = try await .text(hex(client.cryptexNonce(4)))
            default:
                try await client.install(assets(image: one.name.contains("large") ? 200_000 : 1000), ticket: Data(repeating: 5, count: 3000))
                got = .text("")
            }
        }
        #expect(failure == one.error)
        switch one.ok {
        case .text(let list) where list.hasPrefix("<?xml"): #expect(try got == .text(canonical(list)))
        case .list(let all): #expect(got == .list(all.map { String($0.split(separator: " ")[0]) }))
        default: #expect(got == one.ok)
        }
        let sent = withoutReceipts(await phone.sent()[0])
        if let wanted = one.sent { #expect(hex(sent) == hex(wanted)) }
        #expect(sent.count == one.sent_length)
        #expect(hex(SHA256.hash(data: sent)) == one.sent_sha256)
    }
}

/// The whole of it, with made-up files in a folder.
@Suite final class DdiTests {
    let folder = URL.temporaryDirectory.appending(path: "ddi-\(UUID().uuidString)")

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let assets = try assets(image: 1000)
        try vectors.manifest.write(to: folder.appending(path: "BuildManifest.plist"))
        for (name, data) in [("", assets.image), (".trustcache", assets.trustcache), (".cryptex_info", assets.info), (".root_hash", assets.volumehash)] {
            try data.write(to: folder.appending(path: "Image.dmg" + name))
        }
    }
    deinit { try? FileManager.default.removeItem(at: folder) }

    private let signed = Data(vectors.tickets[0].answer.utf8)

    @Test func asksNothingIfAllIsThere() async throws {
        let phone = Cryptexd([])
        #expect(try await Ddi.request(phone, folder: folder) == nil)
        #expect(await phone.sent().isEmpty)
    }

    @Test func asksThePhoneAndMakesTheRequest() async throws {
        let phone = Cryptexd([answer("installed, none"), answer("chip"), answer("nonce")], checks: [Ddi.noImage])
        var got = try dictionary(#require(try await Ddi.request(phone, folder: folder)))
        #expect(UUID(uuidString: got["@UUID"] as? String ?? "") != nil)
        got["@UUID"] = vectors.uuid
        let list = try PropertyListSerialization.data(fromPropertyList: got, format: .xml, options: 0)
        #expect(try String(decoding: list, as: UTF8.self) == canonical(vectors.requests[0].ok!))
        #expect(await phone.sent().count == 3)
    }

    @Test func saysWhyThereIsNoRequest() async {
        let other = Cryptexd([], checks: ["pairing-rejected"])
        #expect(await why { try await Ddi.request(other, folder: self.folder) } == "pairing-rejected")
        let stuck = Cryptexd([answer("installed")], checks: [Ddi.noImage])
        #expect(await why { try await Ddi.request(stuck, folder: self.folder) } == "restart-needed")
        let refused = Cryptexd([answer("installed, none"), answer("chip, refused")], checks: [Ddi.noImage])
        #expect(await why { try await Ddi.request(refused, folder: self.folder) } == "chip: cryptexd routine `read-personalization-id` failed: EPERM (1)")
        let empty = Cryptexd([], checks: [Ddi.noImage])
        #expect(await why { try await Ddi.request(empty, folder: self.folder.appending(path: "none")) }?.hasPrefix("files: ") == true)
    }

    @Test func installsAndWaitsForTheServices() async throws {
        let phone = Cryptexd([answer("install")], checks: [Ddi.noImage, Ddi.noImage, nil])
        try await Ddi.install(phone, folder: folder, answer: signed, pause: 0.001)
        let sent = await phone.sent()
        #expect(sent.count == 1)
        #expect(sent[0].range(of: Data([1, 2, 3])) != nil) // Apple's ticket
    }

    @Test func saysWhyItIsNotInstalled() async {
        let never = Cryptexd([answer("install")], checks: [Ddi.noImage])
        #expect(await why { try await Ddi.install(never, folder: self.folder, answer: self.signed, pause: 0.001) } == "restart-needed")
        let refused = Cryptexd([answer("install, refused")])
        #expect(await why { try await Ddi.install(refused, folder: self.folder, answer: self.signed, pause: 0.001) }?.hasPrefix("install: cryptexd routine `install` failed: The nonce") == true)
        let unasked = Cryptexd([])
        #expect(await why { try await Ddi.install(unasked, folder: self.folder, answer: Data("STATUS=94&MESSAGE=No.".utf8), pause: 0.001) } == "Apple: STATUS=94&MESSAGE=No.")
        #expect(await unasked.sent().isEmpty)
    }
}
