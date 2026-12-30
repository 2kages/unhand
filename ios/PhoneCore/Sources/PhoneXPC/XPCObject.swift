// Ported from idevice 0.1.69, src/xpc/format.rs and src/xpc/xpc_macro.rs, Copyright (c) 2026 Jackson Coxson, MIT
// (ios/licenses/idevice-MIT.txt).
import Foundation
import PhoneBytes

/// A value as Apple's XPC knows it. Written in Swift as it looks: `["enable": true, "names": ["a", "b"], "size": .uint64(5)]`.
/// Whole numbers have no such short form, since the phone refuses one kind where it wants the other.
public enum XPCObject: Equatable, Sendable {
    case null
    case bool(Bool)
    case dictionary(XPCDictionary)
    case array([XPCObject])
    case double(Double)
    case int64(Int64)
    case uint64(UInt64)
    /// Since 1970. Not a `Date`, which can't hold all of it.
    case date(nanoseconds: UInt64)
    case string(String)
    case data(Data)
    case uuid(UUID)
    /// Says that `RemoteXpcClient.sendFileTransfer` will bring the bytes, under this number.
    indirect case fileTransfer(msgId: UInt64, data: XPCObject)
}

/// Keeps the order in which it was filled, which is the order on the wire. The system's XPC has a type of this name too: who
/// needs to name this one adds `import struct PhoneXPC.XPCDictionary`.
public struct XPCDictionary: Equatable, Sendable, Sequence, ExpressibleByDictionaryLiteral {
    public private(set) var keys: [String] = []
    private var values: [XPCObject] = []

    public init() {}
    public init(dictionaryLiteral elements: (String, XPCObject)...) {
        for (key, value) in elements { self[key] = value }
    }

    public var isEmpty: Bool { keys.isEmpty }
    public var count: Int { keys.count }
    public func makeIterator() -> Zip2Sequence<[String], [XPCObject]>.Iterator { zip(keys, values).makeIterator() }

    /// A new key goes to the end, a known one keeps its place.
    public subscript(key: String) -> XPCObject? {
        get { keys.firstIndex(of: key).map { values[$0] } }
        set {
            switch (keys.firstIndex(of: key), newValue) {
            case (let at?, let value?): values[at] = value
            case (let at?, nil): keys.remove(at: at); values.remove(at: at)
            case (nil, let value?): keys.append(key); values.append(value)
            case (nil, nil): break
            }
        }
    }
}

extension XPCObject: ExpressibleByStringLiteral, ExpressibleByBooleanLiteral, ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral {
    public init(stringLiteral value: String) { self = .string(value) }
    public init(booleanLiteral value: Bool) { self = .bool(value) }
    public init(arrayLiteral elements: XPCObject...) { self = .array(elements) }
    public init(dictionaryLiteral elements: (String, XPCObject)...) {
        var all = XPCDictionary()
        for (key, value) in elements { all[key] = value }
        self = .dictionary(all)
    }
}

/// Reading what the phone sent. The Rust code turns every answer into a property list first; these give what it would find
/// there, so a number may be of either kind, and a UUID or a null is also a string.
extension XPCObject {
    public var asDictionary: XPCDictionary? { if case .dictionary(let v) = self { v } else { nil } }
    public var asArray: [XPCObject]? { if case .array(let v) = self { v } else { nil } }
    public var asData: Data? { if case .data(let v) = self { v } else { nil } }
    public var asBoolean: Bool? { if case .bool(let v) = self { v } else { nil } }
    public var asReal: Double? { if case .double(let v) = self { v } else { nil } }
    public var asString: String? {
        switch self {
        case .string(let v): v
        case .uuid(let v): v.uuidString.lowercased()
        case .null: ""
        default: nil
        }
    }
    public var asSignedInteger: Int64? {
        switch self {
        case .int64(let v): v
        case .uint64(let v): Int64(exactly: v)
        default: nil
        }
    }
    public var asUnsignedInteger: UInt64? {
        switch self {
        case .int64(let v): UInt64(exactly: v)
        case .uint64(let v): v
        default: nil
        }
    }
    /// What a dictionary holds under `key`.
    public subscript(key: String) -> XPCObject? { asDictionary?[key] }
}

extension XPCObject: CustomStringConvertible {
    /// For a log. Bytes are only counted.
    public var description: String {
        switch self {
        case .null: "null"
        case .bool(let v): "\(v)"
        case .dictionary(let v): "{" + v.map { "\($0): \($1)" }.joined(separator: ", ") + "}"
        case .array(let v): "[" + v.map(\.description).joined(separator: ", ") + "]"
        case .double(let v): "\(v)"
        case .int64(let v): "\(v)"
        case .uint64(let v): "\(v)"
        case .date(let v): "\(Date(timeIntervalSince1970: Double(v) / 1e9))"
        case .string(let v): "\"\(v)\""
        case .data(let v): "<\(v.count) bytes>"
        case .uuid(let v): v.uuidString.lowercased()
        case .fileTransfer(let id, let v): "file \(id): \(v)"
        }
    }
}

// MARK: - On the wire

private enum Kind {
    static let null: UInt32 = 0x1000, bool: UInt32 = 0x2000, int64: UInt32 = 0x3000, uint64: UInt32 = 0x4000, double: UInt32 = 0x5000
    static let date: UInt32 = 0x7000, data: UInt32 = 0x8000, string: UInt32 = 0x9000, uuid: UInt32 = 0xa000
    static let array: UInt32 = 0xe000, dictionary: UInt32 = 0xf000, fileTransfer: UInt32 = 0x1a000
}

/// Texts and bytes are filled up to a multiple of four.
private func padding(_ count: Int) -> Int { (4 - count % 4) % 4 }

extension Data {
    mutating func append<T: FixedWidthInteger>(little value: T) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }
}

extension XPCObject {
    static let magic: UInt32 = 0x42133742
    static let version: UInt32 = 5

    public func encode() -> Data {
        var out = Data()
        out.append(little: Self.magic)
        out.append(little: Self.version)
        write(to: &out)
        return out
    }

    private func write(to out: inout Data) {
        switch self {
        case .null: out.append(little: Kind.null)
        case .bool(let v):
            out.append(little: Kind.bool)
            out.append(contentsOf: [v ? 1 : 0, 0, 0, 0])
        case .dictionary(let all):
            out.append(little: Kind.dictionary)
            Self.counted(all.count, to: &out) { out in
                for (key, value) in all {
                    Self.write(text: key, to: &out)
                    value.write(to: &out)
                }
            }
        case .array(let all):
            out.append(little: Kind.array)
            Self.counted(all.count, to: &out) { out in all.forEach { $0.write(to: &out) } }
        case .double(let v):
            out.append(little: Kind.double)
            out.append(little: v.bitPattern)
        case .int64(let v):
            out.append(little: Kind.int64)
            out.append(little: v)
        case .uint64(let v):
            out.append(little: Kind.uint64)
            out.append(little: v)
        case .date(let v):
            out.append(little: Kind.date)
            out.append(little: v)
        case .string(let v):
            out.append(little: Kind.string)
            out.append(little: UInt32(v.utf8.count + 1))
            Self.write(text: v, to: &out)
        case .data(let v):
            out.append(little: Kind.data)
            out.append(little: UInt32(v.count))
            out.append(v)
            out.append(Data(count: padding(v.count)))
        case .uuid(let v):
            out.append(little: Kind.uuid)
            Swift.withUnsafeBytes(of: v.uuid) { out.append(contentsOf: $0) }
        case .fileTransfer(let id, let v):
            out.append(little: Kind.fileTransfer)
            out.append(little: id)
            v.write(to: &out)
        }
    }

    /// Before the members go the length of what follows and their number.
    private static func counted(_ count: Int, to out: inout Data, _ members: (inout Data) -> Void) {
        let place = out.count
        out.append(little: UInt32(0))
        out.append(little: UInt32(count))
        members(&out)
        let length = UInt32(out.count - place - 4)
        out.replaceSubrange(place..<place + 4, with: Swift.withUnsafeBytes(of: length.littleEndian) { Data($0) })
    }

    private static func write(text: String, to out: inout Data) {
        out.append(contentsOf: text.utf8)
        out.append(Data(count: 1 + padding(text.utf8.count + 1)))
    }

    public static func decode(_ data: Data) throws -> XPCObject {
        try data.withUnsafeBytes { bytes in
            var reader = Reader(bytes: bytes)
            guard try reader.number(UInt32.self) == magic else { throw Failure("invalid XPC magic") }
            guard try reader.number(UInt32.self) == version else { throw Failure("unexpected XPC version") }
            return try reader.object()
        }
    }
}

private struct Reader {
    let bytes: UnsafeRawBufferPointer
    var at = 0

    mutating func take(_ count: Int) throws -> UnsafeRawBufferPointer {
        guard count <= bytes.count - at else { throw Failure("malformed XPC message") }
        defer { at += count }
        return UnsafeRawBufferPointer(rebasing: bytes[at..<at + count])
    }

    mutating func number<T: FixedWidthInteger>(_: T.Type) throws -> T {
        T(littleEndian: try take(MemoryLayout<T>.size).loadUnaligned(as: T.self))
    }

    /// Ends with a zero byte, which `raw` includes.
    func text(_ raw: UnsafeRawBufferPointer) throws -> String {
        guard raw.last == 0, !raw.dropLast().contains(0), let text = String(validating: raw.dropLast(), as: UTF8.self) else { throw Failure("invalid C string") }
        return text
    }

    mutating func key() throws -> String {
        guard at < bytes.count, let end = bytes[at...].firstIndex(of: 0) else { throw Failure("invalid C string") }
        let raw = try take(end - at + 1)
        at += padding(raw.count)
        return try text(raw)
    }

    mutating func object() throws -> XPCObject {
        let kind = try number(UInt32.self)
        switch kind {
        case Kind.null: return .null
        case Kind.bool: return .bool(try take(4)[0] != 0)
        case Kind.dictionary:
            _ = try number(UInt32.self) // its length, which the members tell too
            var all = XPCDictionary()
            for _ in 0..<(try number(UInt32.self)) {
                let key = try key()
                all[key] = try object()
            }
            return .dictionary(all)
        case Kind.array:
            _ = try number(UInt32.self)
            var all: [XPCObject] = []
            for _ in 0..<(try number(UInt32.self)) { all.append(try object()) }
            return .array(all)
        case Kind.double: return .double(Double(bitPattern: try number(UInt64.self)))
        case Kind.int64: return .int64(try number(Int64.self))
        case Kind.uint64: return .uint64(try number(UInt64.self))
        case Kind.date: return .date(nanoseconds: try number(UInt64.self))
        case Kind.string:
            let raw = try take(Int(try number(UInt32.self)))
            at += padding(raw.count)
            return .string(try text(raw))
        case Kind.data:
            let raw = try take(Int(try number(UInt32.self)))
            at += padding(raw.count)
            return .data(Data(raw))
        case Kind.uuid: return .uuid(UUID(uuid: try take(16).loadUnaligned(as: uuid_t.self)))
        case Kind.fileTransfer:
            let id = try number(UInt64.self)
            return .fileTransfer(msgId: id, data: try object())
        default: throw Failure("unknown XPC type: \(kind)")
        }
    }
}

// MARK: - Messages

/// An object on its way, or none, with flags that say what it is for.
struct XPCMessage: Equatable {
    struct Flags: OptionSet {
        let rawValue: UInt32
        static let alwaysSet = Flags(rawValue: 0x1), data = Flags(rawValue: 0x100), wantingReply = Flags(rawValue: 0x10000), reply = Flags(rawValue: 0x20000)
        static let fileTxStreamRequest = Flags(rawValue: 0x100000), initHandshake = Flags(rawValue: 0x400000)
    }
    static let magic: UInt32 = 0x29b00b92
    static let headerCount = 24

    var flags: Flags = .alwaysSet
    var message: XPCObject?
    var id: UInt64

    func encode() -> Data {
        let body = message?.encode() ?? Data()
        var out = Data(capacity: Self.headerCount + body.count)
        out.append(little: Self.magic)
        out.append(little: flags.rawValue)
        out.append(little: UInt64(body.count))
        out.append(little: id)
        out.append(body)
        return out
    }

    /// The message at the start of `data` and how many bytes it takes up. Nil: not all of it is there yet.
    static func decode(_ data: Data) throws -> (XPCMessage, count: Int)? {
        guard data.count >= headerCount else { return nil }
        let (magic, flags, length, id) = data.withUnsafeBytes { bytes in
            (UInt32(littleEndian: bytes.loadUnaligned(as: UInt32.self)), UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: 4, as: UInt32.self)),
             UInt64(littleEndian: bytes.loadUnaligned(fromByteOffset: 8, as: UInt64.self)), UInt64(littleEndian: bytes.loadUnaligned(fromByteOffset: 16, as: UInt64.self)))
        }
        guard magic == Self.magic else { throw Failure("malformed XPC message") }
        guard length <= UInt64(data.count - headerCount) else { return nil }
        let count = headerCount + Int(length)
        let body = data.dropFirst(headerCount).prefix(Int(length))
        return (XPCMessage(flags: Flags(rawValue: flags), message: body.isEmpty ? nil : try .decode(body), id: id), count)
    }
}
