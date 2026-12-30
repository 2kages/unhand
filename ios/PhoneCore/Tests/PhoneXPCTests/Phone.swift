import CryptoKit
import Foundation
import PhoneBytes
import Testing
@testable import PhoneXPC

/// A connection whose other side says what it was given, in parts of `step` bytes, and then ends; what we say is kept.
final class Script: ByteStream, @unchecked Sendable {
    private let lock = NSLock()
    private var inbound: Data
    private let step: Int
    private var out = Data()
    private var closed = false

    init(_ inbound: Data, step: Int = .max) {
        self.inbound = inbound
        self.step = step
    }

    var written: Data { lock.withLock { out } }
    var isClosed: Bool { lock.withLock { closed } }

    func read(upTo max: Int) async throws -> Data {
        lock.withLock {
            let part = Data(inbound.prefix(min(max, step)))
            inbound = inbound.dropFirst(part.count)
            return part
        }
    }
    func write(_ data: Data) async throws { lock.withLock { out.append(data) } }
    func close() { lock.withLock { closed = true } }
}

extension Data {
    init(hex: String) {
        let digits = Array(hex.utf8).map { $0 < 0x3a ? $0 - 0x30 : $0 - 0x57 }
        self.init(stride(from: 0, to: digits.count, by: 2).map { digits[$0] << 4 | digits[$0 + 1] })
    }
    var hex: String { map { String(format: "%02x", $0) }.joined() }
    /// The same bytes as `pattern` in the Rust code.
    static func pattern(_ count: Int) -> Data { Data((0..<count).map { UInt8(truncatingIfNeeded: $0 * 7 + $0 / 251) }) }
}

extension XPCObject {
    /// As `plain` in the Rust code writes down what it reads.
    var plain: Any {
        switch self {
        case .dictionary(let all): Dictionary(uniqueKeysWithValues: all.map { ($0, $1.plain) })
        case .array(let all): all.map(\.plain)
        case .bool(let v): v
        case .data(let v): "data:" + v.hex
        case .date(let v): "date:\(v)"
        case .double(let v): "real:" + String(format: "%016lx", v.bitPattern)
        case .int64, .uint64: "int:" + (asSignedInteger.map(String.init) ?? asUnsignedInteger.map(String.init)!)
        case .null, .string, .uuid: asString!
        case .fileTransfer(let id, let v): ["msg_id": "int:\(id)", "data": v.plain]
        }
    }
}

func same(_ a: Any?, _ b: Any?) -> Bool { (a as? NSObject) == (b as? NSObject) }

typealias Vector = [String: Any]

func vectors(_ file: String, _ part: String, in bundle: Bundle) throws -> [Vector] {
    let url = try #require(bundle.url(forResource: file, withExtension: "json", subdirectory: "Vectors"))
    let all = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    return try #require(all[part] as? [Vector])
}

/// Has `work` talk to the phone of a vector, which hands out its bytes in parts of several sizes, and expects of it what the
/// Rust code did: the same bytes sent, and the same answer or error.
func replay(_ vector: Vector, _ work: (Script) async throws -> Any?) async throws {
    let name = vector["name"] as? String ?? ""
    let inbound = Data(hex: vector["inbound"] as! String)
    for step in inbound.count > 100_000 ? [.max] : [.max, 1000, 11] {
        let stream = Script(inbound, step: step)
        do {
            let answer = try await work(stream) ?? NSNull()
            #expect(vector["error"] == nil, "\(name): no error")
            #expect(same(answer, vector["answer"]), "\(name): \(answer)")
        } catch let failure as Failure {
            let expected = try #require(vector["error"] as? String, "\(name): \(failure)")
            #expect(expected.replacingOccurrences(of: "unexpected response from device: ", with: "") == failure.why)
        }
        if let written = vector["written"] as? String {
            #expect(stream.written.hex == written, "\(name)")
        } else {
            #expect(stream.written.count == vector["count"] as? Int, "\(name)")
            #expect(Data(SHA256.hash(data: stream.written)).hex == vector["sha256"] as? String, "\(name)")
        }
        #expect(stream.isClosed, "\(name): still open")
    }
}
