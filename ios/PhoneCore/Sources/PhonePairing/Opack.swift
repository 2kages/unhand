// Ported from idevice 0.1.69, src/remote_pairing/opack.rs, Copyright (c) 2026 Jackson Coxson, MIT (ios/licenses/idevice-MIT.txt).
import Foundation
import PhoneBytes

/// Apple's compact form of a property list. What a phone tells about itself while pairing comes in it.
indirect enum Opack: Equatable {
    case bool(Bool)
    case integer(UInt64)
    case real(Double)
    case string(String)
    case data(Data)
    case array([Opack])
    /// In the order it is written in.
    case dictionary([Entry])

    struct Entry: Equatable {
        let key: String
        let value: Opack
    }

    subscript(key: String) -> Opack? {
        guard case .dictionary(let entries) = self else { return nil }
        return entries.last { $0.key == key }?.value
    }

    var string: String? { if case .string(let value) = self { value } else { nil } }
    var data: Data? { if case .data(let value) = self { value } else { nil } }
}

extension Opack: ExpressibleByBooleanLiteral, ExpressibleByIntegerLiteral, ExpressibleByStringLiteral, ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral {
    init(booleanLiteral value: Bool) { self = .bool(value) }
    init(integerLiteral value: UInt64) { self = .integer(value) }
    init(stringLiteral value: String) { self = .string(value) }
    init(arrayLiteral elements: Opack...) { self = .array(elements) }
    init(dictionaryLiteral elements: (String, Opack)...) { self = .dictionary(elements.map { Entry(key: $0, value: $1) }) }
}

// MARK: Writing

extension Opack {
    func encoded() -> Data {
        var out = Data()
        write(to: &out)
        return out
    }

    private func write(to out: inout Data) {
        switch self {
        case .dictionary(let entries):
            out.append(entries.count < 15 ? 0xE0 + UInt8(entries.count) : 0xEF)
            for entry in entries {
                Opack.string(entry.key).write(to: &out)
                entry.value.write(to: &out)
            }
            if entries.count > 14 { out.append(0x03) }
        case .array(let items):
            out.append(items.count < 15 ? 0xD0 + UInt8(items.count) : 0xDF)
            for item in items { item.write(to: &out) }
            if items.count > 14 { out.append(0x03) }
        case .bool(let value):
            out.append(value ? 1 : 2)
        case .integer(let value):
            if value <= 0x27 {
                out.append(UInt8(value) + 8)
            } else if let small = UInt8(exactly: value) {
                out += [0x30, small]
            } else if let middle = UInt32(exactly: value) {
                out += [0x32] + Data(littleEndian: middle)
            } else {
                out += [0x33] + Data(littleEndian: value)
            }
        case .real(let value):
            if Double(Float(value)) == value {
                out += [0x35] + Data(bigEndian: Float(value).bitPattern)
            } else {
                out += [0x36] + Data(bigEndian: value.bitPattern)
            }
        case .string(let value): Self.write(Data(value.utf8), short: 0x40, long: 0x61, to: &out)
        case .data(let value): Self.write(value, short: 0x70, long: 0x91, to: &out)
        }
    }

    private static func write(_ bytes: Data, short: UInt8, long: UInt8, to out: inout Data) {
        if bytes.count <= 0x20 {
            out.append(short + UInt8(bytes.count))
        } else if let count = UInt8(exactly: bytes.count) {
            out += [long, count]
        } else if let count = UInt16(exactly: bytes.count) {
            out += [long + 1] + Data(littleEndian: count)
        } else if let count = UInt32(exactly: bytes.count) {
            out += [long + 2] + Data(littleEndian: count)
        } else {
            out += [long + 3] + Data(littleEndian: UInt64(bytes.count))
        }
        out += bytes
    }
}

// MARK: Reading

extension Opack {
    init(decoding bytes: Data) throws {
        var reader = Reader(rest: bytes[...])
        self = try reader.value(depth: 0)
        guard reader.rest.isEmpty else { throw Failure("unexpected trailing bytes after OPACK payload: \(reader.rest.count)") }
    }

    private struct Reader {
        var rest: Data
        /// Every single value so far, in the order it first came, names too. The writer points back at one instead of
        /// repeating it: a phone whose name is its model does so.
        var seen: [Opack] = []

        mutating func value(depth: Int) throws -> Opack {
            // Whoever reaches us can send this; one that nests without end must not use up the stack.
            guard depth < 32 else { throw Failure("OPACK nested too deep") }
            let tag = try UInt8(number(1))
            switch tag {
            case 0x01: return true
            case 0x02: return false
            case 0x08...0x2F: return .integer(UInt64(tag) - 8)
            case 0x30...0x33: return try remember(.integer(number(1 << Int(tag - 0x30))))
            case 0x35: return try remember(.real(Double(Float(bitPattern: UInt32(number(4)).byteSwapped))))
            case 0x36: return try remember(.real(Double(bitPattern: number(8).byteSwapped)))
            case 0x40...0x64:
                guard let text = try String(data: sized(tag, short: 0x40, long: 0x61), encoding: .utf8) else { throw Failure("invalid UTF-8 string in OPACK payload") }
                return remember(.string(text))
            case 0x70...0x94: return try remember(.data(sized(tag, short: 0x70, long: 0x91)))
            case 0xA0...0xC0: return try lookUp(UInt64(tag - 0xA0))
            case 0xC1...0xC4: return try lookUp(number(1 << Int(tag - 0xC1)))
            case 0xD0...0xDF:
                var items: [Opack] = []
                while try more(items.count, of: tag == 0xDF ? nil : Int(tag - 0xD0)) { try items.append(value(depth: depth + 1)) }
                return .array(items)
            case 0xE0...0xEF:
                var entries: [Entry] = []
                while try more(entries.count, of: tag == 0xEF ? nil : Int(tag - 0xE0)) {
                    guard let key = try value(depth: depth + 1).string else { throw Failure("dictionary key is not a string") }
                    try entries.append(Entry(key: key, value: value(depth: depth + 1)))
                }
                return .dictionary(entries)
            case 0x03: throw Failure("unexpected OPACK terminator")
            default: throw Failure("unsupported OPACK tag: 0x\(String(tag, radix: 16))")
            }
        }

        /// Whether another item follows. A list without a count ends with a mark, which is taken here.
        private mutating func more(_ have: Int, of count: Int?) throws -> Bool {
            if let count { return have < count }
            guard rest.first == 0x03 else { return true }
            rest = rest.dropFirst()
            return false
        }

        private mutating func remember(_ value: Opack) -> Opack {
            if !seen.contains(value) { seen.append(value) }
            return value
        }

        private func lookUp(_ index: UInt64) throws -> Opack {
            guard index < seen.count else { throw Failure("OPACK back-reference \(index) out of range, only \(seen.count) objects seen") }
            return seen[Int(index)]
        }

        private mutating func sized(_ tag: UInt8, short: UInt8, long: UInt8) throws -> Data {
            try take(tag < long ? UInt64(tag - short) : number(1 << Int(tag - long)))
        }

        /// Little end first.
        private mutating func number(_ size: UInt64) throws -> UInt64 {
            try take(size).reversed().reduce(0) { $0 << 8 | UInt64($1) }
        }

        private mutating func take(_ count: UInt64) throws -> Data {
            guard count <= rest.count else { throw Failure("unexpected EOF while reading \(count) bytes of OPACK") }
            defer { rest = rest.dropFirst(Int(count)) }
            return Data(rest.prefix(Int(count)))
        }
    }
}
