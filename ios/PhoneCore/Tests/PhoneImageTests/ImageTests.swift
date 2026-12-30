import CryptoKit
import Foundation
import PhoneBytes
import PhoneXPC
import Testing
import struct PhoneXPC.XPCDictionary
@testable import PhoneImage

/// Made by the Rust code (`ios/core/examples/vectors_image.rs`). `PHONE_IMAGE_VECTORS`: another file from it, such as one made
/// with Apple's own manifest, which is not in this repository.
struct Vectors: Decodable {
    /// What came out of the Rust code: `ok` or `error`.
    struct Request: Decodable { let name, identity, chip: String; let ok, error: String? }
    struct Nonce: Decodable { let blob: String; let ok, error: String? }
    struct Ticket: Decodable { let answer: String; let ok, error: String? }
    struct Exchange: Decodable {
        let name, sent_sha256: String
        let answer: Data
        let sent: Data?
        let sent_length: Int
        let ok: Told?
        let error: String?
    }
    enum Told: Decodable, Equatable {
        case text(String), list([String])
        init(from decoder: Decoder) throws {
            let value = try decoder.singleValueContainer()
            self = try (try? .text(value.decode(String.self))) ?? .list(value.decode([String].self))
        }
    }
    let manifest, hello: Data
    let identity, uuid, nonce: String
    let requests: [Request]
    let nonces: [Nonce]
    let tickets: [Ticket]
    let errors: [String]
    let exchanges: [Exchange]
}

let vectors: Vectors = {
    let file = ProcessInfo.processInfo.environment["PHONE_IMAGE_VECTORS"].map { URL(filePath: $0) }
        ?? Bundle.module.url(forResource: "image", withExtension: "json", subdirectory: "Vectors")!
    return try! JSONDecoder().decode(Vectors.self, from: Data(contentsOf: file))
}()

func hex(_ data: some Sequence<UInt8>) -> String { data.map { String(format: "%02x", $0) }.joined() }
func unhex(_ text: String) -> Data {
    let digits = Array(text)
    return Data(stride(from: 0, to: digits.count, by: 2).map { UInt8(String(digits[$0...$0 + 1]), radix: 16)! })
}

/// The same bytes for the same content: a yes stays apart from a one, and the order of keys does not matter.
func canonical(_ list: some StringProtocol) throws -> String {
    let value = try PropertyListSerialization.propertyList(from: Data(list.utf8), format: nil)
    return try String(decoding: PropertyListSerialization.data(fromPropertyList: value, format: .xml, options: 0), as: UTF8.self)
}

func canonical(_ value: XPCObject) throws -> String {
    func plain(_ value: XPCObject) -> Any {
        switch value {
        case .dictionary(let all): Dictionary(uniqueKeysWithValues: all.map { ($0, plain($1)) })
        case .bool(let v): v
        case .int64(let v): v
        case .uint64(let v): v
        case .string(let v): v
        default: fatalError("not in these vectors")
        }
    }
    return try String(decoding: PropertyListSerialization.data(fromPropertyList: plain(value), format: .xml, options: 0), as: UTF8.self)
}

func chip(_ list: String) throws -> XPCObject {
    var all = XPCDictionary()
    for (key, value) in try dictionary(Data(list.utf8)) {
        all[key] = boolean(value).map { .bool($0) } ?? unsigned(value).map { .uint64($0) } ?? (value as? Int64).map { .int64($0) } ?? .string(value as! String)
    }
    return .dictionary(all)
}

/// The words of a failure, which the Rust code puts after what kind it is.
func why(_ work: () async throws -> some Any) async -> String? {
    do { _ = try await work(); return nil } catch { return (error as? Failure)?.why ?? "\(error)" }
}
func bare(_ error: String?) -> String? { error?.replacing("unexpected response from device: ", with: "") }

@Suite struct ImageTests {
    @Test func findsTheCryptexInTheManifest() throws {
        let identity = try selectCryptexBuildIdentity(dictionary(vectors.manifest))
        let list = try PropertyListSerialization.data(fromPropertyList: identity, format: .xml, options: 0)
        #expect(try String(decoding: list, as: UTF8.self) == canonical(vectors.identity))
        #expect(throws: Failure.self) { try selectCryptexBuildIdentity([:]) }
        #expect(throws: Failure.self) { try selectCryptexBuildIdentity(["BuildIdentities": [["Info": ["Variant": "Customer iOS Developer PDI"]], "odd"]]) }
    }

    @Test(arguments: vectors.requests) func asksAppleWhatTheRustCodeAsks(_ one: Vectors.Request) async throws {
        let make = {
            try Ddi.body(dictionary(Data(one.identity.utf8)), chip: chip(one.chip), nonce: unhex(vectors.nonce), uuid: UUID(uuidString: vectors.uuid)!)
        }
        if let ok = one.ok {
            #expect(try String(decoding: make(), as: UTF8.self) == canonical(ok))
        } else {
            let failure = await why(make)
            // One message for what is not a number at all.
            #expect(failure == bare(one.error)?.replacing("is neither an integer nor a string", with: "is not an unsigned integer"))
        }
    }

    @Test func sendsNoTagThatNobodyNamed() throws {
        let identity = try dictionary(Data(vectors.identity.utf8))
        var request = TSSRequest()
        try request.addCryptex1Tags(identity, chip: chip(vectors.requests[0].chip), nonce: unhex(vectors.nonce))
        let wanted = try dictionary(Data(vectors.requests[0].ok!.utf8)).keys.sorted()
        let more = request.tags.merging(["ApECID": 5, "Cryptex1,New": true]) { $1 }
        #expect(try Ddi.allowed(more, identity).keys.sorted() == wanted)
    }

    @Test func asksWithANewNumberEachTime() throws {
        let numbers = try (0..<2).map { _ in
            try #require(try dictionary(Ddi.body(dictionary(Data(vectors.identity.utf8)), chip: chip(vectors.requests[0].chip), nonce: Data()))["@UUID"] as? String)
        }
        #expect(numbers[0] != numbers[1])
        #expect(numbers.allSatisfy { UUID(uuidString: $0) != nil && $0 == $0.uppercased() })
    }

    @Test func readsTheAnswerOfApple() async {
        for one in vectors.tickets {
            let answer = Data(one.answer.utf8)
            if let ok = one.ok {
                #expect(try! hex(Ddi.ticket(answer)) == ok)
            } else {
                #expect(await why { try Ddi.ticket(answer) } == one.error)
            }
        }
    }

    @Test func takesTheNonceOutOfItsWrapping() async {
        for one in vectors.nonces {
            if let ok = one.ok {
                #expect(try! hex(unwrapNonce(unhex(one.blob))) == ok)
            } else {
                #expect(await why { try unwrapNonce(unhex(one.blob)) } == one.error)
            }
        }
        #expect(await why { try unwrapNonce(Data()) } != nil)
    }

    @Test func namesTheErrorsOfThePhone() {
        #expect(vectors.errors.indices.map { describeErrno(Int64($0)) } == vectors.errors)
        #expect(describeErrno(-1) == "errno -1")
    }
}
