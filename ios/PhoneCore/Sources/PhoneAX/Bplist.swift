import Foundation

// Binary property lists. Foundation has no public way to write the references (UIDs) that keyed archives are made of, or
// to read their numbers. What is written here is byte for byte what the Rust crate `plist` 1.11 writes.

extension [UInt8] {
    mutating func append(littleEndian value: some FixedWidthInteger) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }
    mutating func append(bigEndian value: some FixedWidthInteger) {
        Swift.withUnsafeBytes(of: value.bigEndian) { append(contentsOf: $0) }
    }
}

/// A value to be written.
enum Plist {
    /// Encoded already. Two that are equal are written once.
    case scalar([UInt8])
    /// Encoded already, and written for itself even if an equal one is there.
    case own([UInt8])
    case array([Plist])
    case dict([(String, Plist)])

    static func bool(_ value: Bool) -> Plist { .scalar([value ? 0x09 : 0x08]) }

    /// In as few bytes as hold it. Negative ones take eight, those beyond `Int64` sixteen.
    static func int(_ value: Int128) -> Plist {
        if let small = UInt8(exactly: value) { return .scalar([0x10, small]) }
        var bytes: [UInt8]
        if let short = UInt16(exactly: value) {
            bytes = [0x11]
            bytes.append(bigEndian: short)
        } else if let word = UInt32(exactly: value) {
            bytes = [0x12]
            bytes.append(bigEndian: word)
        } else {
            bytes = wide(value)
        }
        return .scalar(bytes)
    }
    static func int(_ value: Int) -> Plist { int(Int128(value)) }

    /// In eight bytes, or in sixteen if it is beyond `Int64`.
    static func wide(_ value: Int128) -> [UInt8] {
        var bytes: [UInt8] = []
        if let long = Int64(exactly: value) {
            bytes.append(0x13)
            bytes.append(bigEndian: long)
        } else {
            bytes.append(0x14)
            bytes.append(bigEndian: value)
        }
        return bytes
    }

    static func string(_ value: String) -> Plist {
        let ascii = Array(value.utf8)
        if ascii.allSatisfy({ $0 < 0x80 }) { return .scalar(head(0x50, ascii.count) + ascii) }
        let units = Array(value.utf16)
        var bytes = head(0x60, units.count)
        for unit in units { bytes.append(bigEndian: unit) }
        return .scalar(bytes)
    }

    static func data(_ value: some Collection<UInt8>) -> Plist { .scalar(head(0x40, value.count) + value) }

    static func uid(_ value: Int) -> Plist {
        var bytes: [UInt8] = []
        if let small = UInt8(exactly: value) {
            bytes = [0x80, small]
        } else if let short = UInt16(exactly: value) {
            bytes = [0x81]
            bytes.append(bigEndian: short)
        } else {
            bytes = [0x83]
            bytes.append(bigEndian: UInt32(value))
        }
        return .scalar(bytes)
    }

    fileprivate static func head(_ type: UInt8, _ count: Int) -> [UInt8] {
        if count < 0x0f { return [type | UInt8(count)] }
        guard case .scalar(let size) = int(count) else { return [] }
        return [type | 0x0f] + size
    }

    /// The whole file. `self` is an array or a dictionary.
    func encoded() -> [UInt8] {
        var writer = Writer(objects: objects())
        writer.write(self, as: writer.name(self))
        return writer.finish()
    }

    /// How many objects the file has.
    private func objects() -> Int {
        var (seen, count) = (Set<[UInt8]>(), 0)
        func visit(_ value: Plist) {
            switch value {
            case .scalar(let bytes): if seen.insert(bytes).inserted { count += 1 }
            case .own: count += 1
            case .array(let items):
                count += 1
                items.forEach(visit)
            case .dict(let entries):
                count += 1
                for (key, value) in entries {
                    visit(.string(key))
                    visit(value)
                }
            }
        }
        visit(self)
        return count
    }

    private struct Writer {
        private var out = Array("bplist00".utf8)
        /// Where each object begins; 0: it is not written yet.
        private var offsets: [Int]
        private var named = 0
        private var names: [[UInt8]: Int] = [:]
        private let nameSize: Int

        init(objects: Int) {
            offsets = Array(repeating: 0, count: objects)
            nameSize = Self.size(objects)
        }

        /// The bytes a number up to `most` takes.
        private static func size(_ most: Int) -> Int { most < 1 << 8 ? 1 : most < 1 << 16 ? 2 : most < 1 << 32 ? 4 : 8 }

        /// The number an object is referred to by, given out in the order the references are written.
        mutating func name(_ value: Plist) -> Int {
            if case .scalar(let bytes) = value {
                if let known = names[bytes] { return known }
                names[bytes] = named
            }
            named += 1
            return named - 1
        }

        /// The object, and all that is in it and not written yet.
        mutating func write(_ value: Plist, as name: Int) {
            guard offsets[name] == 0 else { return }
            offsets[name] = out.count
            switch value {
            case .scalar(let bytes), .own(let bytes): out += bytes
            case .array(let items): write(0xa0, items.count, items)
            case .dict(let entries): write(0xd0, entries.count, entries.map { .string($0.0) } + entries.map(\.1))
            }
        }

        private mutating func write(_ type: UInt8, _ count: Int, _ items: [Plist]) {
            out += Plist.head(type, count)
            let inside = items.map { name($0) }
            for name in inside { append(name, nameSize) }
            for (item, name) in zip(items, inside) { write(item, as: name) }
        }

        private mutating func append(_ number: Int, _ size: Int) {
            for byte in (0..<size).reversed() { out.append(UInt8(truncatingIfNeeded: number >> (8 * byte))) }
        }

        mutating func finish() -> [UInt8] {
            let table = out.count
            let size = Self.size(table)
            for offset in offsets { append(offset, size) }
            out += [0, 0, 0, 0, 0, 0, UInt8(size), UInt8(nameSize)]
            for number in [offsets.count, 0, table] { append(number, 8) }
            return out
        }
    }
}

/// A file that is read where it lies: only what is asked for is looked at. The phone's answers can be megabytes, and iOS
/// gives the extension little memory.
struct Bplist {
    enum Value {
        case bool(Bool)
        case int(Int128)
        case real(Double)
        case string(String)
        case data(ArraySlice<UInt8>)
        case uid(Int)
        /// Objects by their numbers, for `value(_:)`.
        case array([Int])
        case dict([(key: String, value: Int)])
        /// Nothing we have a use for (a date).
        case other
    }

    private let bytes: ArraySlice<UInt8>
    /// The end of the objects and of the table that says where they are.
    private let end: Int
    private let table: Int
    private let offsetSize: Int
    private let refSize: Int
    private let count: Int
    /// The number of the outermost object.
    let top: Int

    init(_ given: ArraySlice<UInt8>) throws {
        var bytes = given
        if !bytes.starts(with: "bplist00".utf8) {
            // The phone sends binary ones only. XML is understood all the same, by way of a binary one.
            guard let plist = try? PropertyListSerialization.propertyList(from: Data(given), format: nil),
                let binary = try? PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0)
            else { throw AxError.archive("not a property list") }
            bytes = Array(binary)[...]
        }
        guard bytes.count >= 40 else { throw AxError.archive("cut short") }
        self.bytes = bytes
        end = bytes.endIndex - 32
        offsetSize = Int(bytes[end + 6])
        refSize = Int(bytes[end + 7])
        func number(_ at: Int) -> Int { Int(clamping: bytes[at..<at + 8].reduce(UInt64(0)) { $0 << 8 | UInt64($1) }) }
        (count, top) = (number(end + 8), number(end + 16))
        let (table, tooFar) = bytes.startIndex.addingReportingOverflow(number(end + 24))
        let (size, tooLong) = count.multipliedReportingOverflow(by: offsetSize)
        let sizes = [1, 2, 3, 4, 8]
        guard sizes.contains(offsetSize), sizes.contains(refSize), !tooFar, !tooLong, table <= end, size <= end - table else {
            throw AxError.archive("a broken trailer")
        }
        self.table = table
    }

    /// Where an object begins.
    private func place(_ object: Int) throws -> Int {
        guard object >= 0, object < count else { throw AxError.archive("a reference to nothing") }
        let offset = try number(table + object * offsetSize, offsetSize)
        guard offset < UInt64(end - bytes.startIndex) else { throw AxError.archive("an object outside the file") }
        return bytes.startIndex + Int(offset)
    }

    /// A key. What it is comes first: a dictionary that is its own key would be read without end.
    private func key(_ object: Int) throws -> String {
        guard [0x5, 0x6].contains(bytes[try place(object)] >> 4), case .string(let key) = try value(object) else {
            throw AxError.archive("a key that is no string")
        }
        return key
    }

    func value(_ object: Int) throws -> Value {
        var at = try place(object)
        let type = bytes[at]
        let low = Int(type & 0x0f)
        at += 1
        switch (type >> 4, low) {
        case (0x0, 8): return .bool(false)
        case (0x0, 9): return .bool(true)
        case (0x1, 0...2): return .int(Int128(try number(at, 1 << low)))
        case (0x1, 3): return .int(Int128(Int64(bitPattern: try number(at, 8))))
        case (0x1, 4):
            guard try number(at, 8) == 0 else { throw AxError.archive("a number too large") }
            return .int(Int128(try number(at + 8, 8)))
        case (0x2, 2): return .real(Double(Float(bitPattern: UInt32(try number(at, 4)))))
        case (0x2, 3): return .real(Double(bitPattern: try number(at, 8)))
        case (0x3, 3): return .other
        case (0x4, _): return .data(bytes[try span(&at, low, 1)])
        case (0x5, _): return .string(String(decoding: bytes[try span(&at, low, 1)], as: UTF8.self))
        case (0x6, _):
            let raw = try span(&at, low, 2)
            let units = stride(from: raw.lowerBound, to: raw.upperBound, by: 2).map { UInt16(bytes[$0]) << 8 | UInt16(bytes[$0 + 1]) }
            return .string(String(decoding: units, as: UTF16.self))
        case (0x8, 0...7): return .uid(Int(clamping: try number(at, low + 1)))
        case (0xa, _): return .array(try references(try span(&at, low, refSize)))
        case (0xd, _):
            let both = try references(try span(&at, low, 2 * refSize))
            let half = both.count / 2
            return .dict(try (0..<half).map { (try key(both[$0]), both[half + $0]) })
        default: throw AxError.archive("an object of unknown type \(type)")
        }
    }

    private func references(_ span: Range<Int>) throws -> [Int] {
        try stride(from: span.lowerBound, to: span.upperBound, by: refSize).map { Int(clamping: try number($0, refSize)) }
    }

    /// Where the contents of a string, a list, … lie, of items of `size` bytes. `at` comes after the type.
    private func span(_ at: inout Int, _ low: Int, _ size: Int) throws -> Range<Int> {
        var items = low
        if low == 0x0f {
            guard at < end else { throw AxError.archive("cut short") }
            let width = 1 << Int(bytes[at] & 0x03)
            items = Int(clamping: try number(at + 1, width))
            at += 1 + width
        }
        let (length, tooLong) = items.multipliedReportingOverflow(by: size)
        guard !tooLong, length <= end - at else { throw AxError.archive("an object longer than the file") }
        return at..<at + length
    }

    private func number(_ at: Int, _ size: Int) throws -> UInt64 {
        guard size <= end - at else { throw AxError.archive("cut short") }
        return bytes[at..<at + size].reduce(0) { $0 << 8 | UInt64($1) }
    }
}
