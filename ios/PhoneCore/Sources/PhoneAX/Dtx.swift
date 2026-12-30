// Ported from iphone-control, crates/ictl-ax/src/dtx.rs,
// Copyright (c) 2026 iphone-control contributors, MIT (ios/licenses/iphone-control-MIT.txt),
// and from idevice 0.1.69, src/services/dvt/message.rs, Copyright (c) 2026 Jackson Coxson, MIT (ios/licenses/idevice-MIT.txt).
//
// DTX, the messages Apple's developer services talk in: a header of 32 bytes, one of 16 for the payload, the arguments, and
// the name of the method called or the value returned.

import Foundation
import PhoneBytes

/// One whole message, its fragments joined.
struct DtxFrame {
    /// What kind it is: the first byte of the payload's header.
    static let ack: UInt8 = 0
    static let invocation: UInt8 = 2
    static let returnValue: UInt8 = 3

    var identifier: UInt32
    var conversation: UInt32
    var channel: Int32
    var expectsReply: Bool
    var type: UInt8
    /// Those of the arguments that are bytes (archives).
    var aux: [ArraySlice<UInt8>] = []
    /// The archived name of the method, or the value returned.
    var data: ArraySlice<UInt8> = []

    var selector: String? { type == Self.invocation && !data.isEmpty ? (try? decode(data))?.asStr : nil }
}

/// Reads messages from a connection.
final class DtxReader {
    /// The largest message taken, its fragments joined. A big answer has a few megabytes.
    static let maxBytes = 64 << 20
    /// The phone's messages come in a handful.
    static let maxFragments = 4096

    private let stream: ByteStream
    private let limit: Int
    private var held = Data()

    init(_ stream: ByteStream, limit: Int = maxBytes) { (self.stream, self.limit) = (stream, limit) }

    func next() async throws -> DtxFrame {
        var payload: [UInt8] = []
        // Fragments that carry nothing do not add to the size, so they are counted too.
        for _ in 0..<Self.maxFragments {
            var head: [UInt8] = []
            try await read(32, onto: &head)
            func word(_ at: Int) -> UInt32 { head[...].littleEndian(at) }
            guard word(0) == 0x1F3D_5B79 else { throw AxError.io("not a DTX message") }
            let (fragment, fragments) = (word(8) & 0xffff, word(8) >> 16)
            guard fragments > 0 else { throw AxError.io("invalid DTX frame: fragment_count is 0") }
            guard fragment < fragments else {
                throw AxError.io("invalid DTX frame: fragment_id (\(fragment)) >= fragment_count (\(fragments))")
            }
            // With several fragments the first one is a header alone.
            if fragments > 1, fragment == 0 { continue }
            let length = Int(word(12))
            guard payload.count + length <= limit else { throw AxError.io("DTX message too large") }
            try await read(length, onto: &payload)
            if fragment == fragments - 1 {
                return try Self.parse(payload, DtxFrame(
                    identifier: word(16), conversation: word(20), channel: Int32(bitPattern: word(24)), expectsReply: word(28) == 1, type: 0))
            }
        }
        throw AxError.io("DTX message in too many fragments")
    }

    /// As it comes: a header can claim any length, so no room is made for it before.
    private func read(_ count: Int, onto bytes: inout [UInt8]) async throws {
        var missing = count
        while missing > 0 {
            if held.isEmpty { held = try await stream.read(upTo: 64 << 10) }
            guard !held.isEmpty else { throw AxError.io("DTX message cut short") }
            let part = held.prefix(missing)
            bytes.append(contentsOf: part)
            held = held.dropFirst(part.count)
            missing -= part.count
        }
    }

    private static func parse(_ payload: [UInt8], _ head: DtxFrame) throws -> DtxFrame {
        guard payload.count >= 16 else {
            throw AxError.io("DTX payload header shorter than 16 bytes (\(payload.count) bytes)")
        }
        let (aux, total) = (Int(payload[...].littleEndian(4) as UInt32), Int(payload[...].littleEndian(8) as UInt32))
        guard total >= aux else { throw AxError.io("invalid DTX payload header: total_length (\(total)) < aux_length (\(aux))") }
        guard total <= payload.count - 16 else {
            throw AxError.io("DTX payload total_length (\(total)) exceeds frame body (\(payload.count - 16) bytes)")
        }
        var frame = head
        frame.type = payload[0]
        frame.aux = arguments(payload[16..<16 + aux]) ?? []
        frame.data = payload[(16 + aux)..<(16 + total)]
        return frame
    }

    /// The byte strings among the arguments, in either of the two layouts. nil: malformed.
    static func arguments(_ raw: ArraySlice<UInt8>) -> [ArraySlice<UInt8>]? {
        if raw.isEmpty { return [] }
        guard raw.count >= 16 else { return nil }
        var arrays: [ArraySlice<UInt8>] = []
        var rest = raw.dropFirst(16)
        if raw.first == 0xF0 {
            // Pairs of a key, which says nothing, and a value.
            guard let length = Int(exactly: raw.dropFirst(8).littleEndian(0) as UInt64), length <= rest.count else { return nil }
            rest = rest.prefix(length)
            while !rest.isEmpty {
                guard primitive(&rest) != nil, let value = primitive(&rest) else { return nil }
                if case .bytes(let bytes) = value { arrays.append(bytes) }
            }
            return arrays
        }
        while rest.count >= 4 {
            switch rest.littleEndian(0) as UInt32 {
            case 0x0a: rest = rest.dropFirst(4) // stands between values
            case 0xf0:
                // A dictionary within the list. What we want is never in one.
                guard rest.count >= 16, let length = Int(exactly: rest.littleEndian(8) as UInt64), length <= rest.count - 16 else { return nil }
                rest = rest.dropFirst(16 + length)
            default:
                guard let value = primitive(&rest) else { return nil }
                if case .bytes(let bytes) = value { arrays.append(bytes) }
            }
        }
        return arrays
    }

    private enum Primitive { case bytes(ArraySlice<UInt8>), other }

    private static func primitive(_ rest: inout ArraySlice<UInt8>) -> Primitive? {
        func take(_ count: Int) -> ArraySlice<UInt8>? {
            guard rest.count >= count else { return nil }
            defer { rest = rest.dropFirst(count) }
            return rest.prefix(count)
        }
        guard let type = take(4)?.littleEndian(0) as UInt32? else { return nil }
        switch type & 0xff {
        case 0x01, 0x02:
            guard let length = take(4)?.littleEndian(0) as UInt32?, let bytes = take(Int(length)) else { return nil }
            if type & 0xff == 0x02 { return .bytes(bytes) }
            return String(validating: bytes, as: UTF8.self) == nil ? nil : .other
        case 0x03: return take(4) == nil ? nil : .other
        case 0x06, 0x09: return take(8) == nil ? nil : .other
        case 0x0a: return .other
        default: return nil
        }
    }
}

extension ArraySlice<UInt8> {
    fileprivate func littleEndian<T: FixedWidthInteger>(_ at: Int) -> T {
        let from = startIndex + at
        return self[from..<from + T.bitWidth / 8].reversed().reduce(0) { $0 << 8 | T(truncatingIfNeeded: $1) }
    }
}

/// A call of a method of the other side, on the one channel there is. `args` are archives.
func invocation(_ identifier: UInt32, _ selector: String, _ args: [[UInt8]] = [], expectsReply: Bool = false) -> [UInt8] {
    var aux: [UInt8] = []
    if !args.isEmpty {
        for word in [496, 0, args.reduce(0) { $0 + 12 + $1.count }, 0] { aux.append(littleEndian: UInt32(word)) }
        for arg in args {
            for word in [0x0a, 0x02, arg.count] { aux.append(littleEndian: UInt32(word)) }
            aux += arg
        }
    }
    return message(identifier, 0, 0, expectsReply, DtxFrame.invocation, aux, encodeScalar(.string(selector)))
}

/// What a message that wants a reply gets: a value, or just the word that it came.
func reply(_ to: DtxFrame, _ value: Plist? = nil) -> [UInt8] {
    let data = value.map(encodeScalar) ?? []
    return message(to.identifier, to.conversation &+ 1, to.channel, false, value == nil ? DtxFrame.ack : DtxFrame.returnValue, [], data)
}

private func message(
    _ identifier: UInt32, _ conversation: UInt32, _ channel: Int32, _ expectsReply: Bool, _ type: UInt8, _ aux: [UInt8], _ data: [UInt8]
) -> [UInt8] {
    var out: [UInt8] = []
    out.reserveCapacity(48 + aux.count + data.count)
    out.append(littleEndian: UInt32(0x1F3D_5B79))
    out.append(littleEndian: UInt32(32))
    out.append(littleEndian: UInt16(0)) // the first
    out.append(littleEndian: UInt16(1)) // of one fragment
    out.append(littleEndian: UInt32(16 + aux.count + data.count))
    out.append(littleEndian: identifier)
    out.append(littleEndian: conversation)
    out.append(littleEndian: channel)
    out.append(littleEndian: UInt32(expectsReply ? 1 : 0))
    out += [type, 0, 0, 0]
    out.append(littleEndian: UInt32(aux.count))
    out.append(littleEndian: UInt32(aux.count + data.count))
    out.append(littleEndian: UInt32(0))
    return out + aux + data
}
