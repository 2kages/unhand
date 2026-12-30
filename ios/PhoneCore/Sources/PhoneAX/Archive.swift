// Ported from iphone-control, crates/ictl-ax/src/archive.rs,
// Copyright (c) 2026 iphone-control contributors, MIT (ios/licenses/iphone-control-MIT.txt).
//
// Keyed archives (what `NSKeyedArchiver` writes), which carry everything that is said to the phone's screen reader. They hold
// instances of classes that do not exist here, so they are read as they are and not made into objects.

import Foundation

/// A value from an archive.
enum Obj: Equatable, Sendable {
    case null
    case bool(Bool)
    /// Wide enough for negative numbers and for ids of objects beyond `Int64`.
    case int(Int128)
    case real(Double)
    case str(String)
    case data(ArraySlice<UInt8>)
    case array([Obj])
    /// Keys keep their type: attributes of elements are named by numbers.
    case dict([Entry])
    /// An `NSValue` with a CGRect.
    case rect(Frame)
    /// An `NSValue` with a CGPoint.
    case point(Point)
    /// An instance of any other class.
    case object(String, [Field])

    struct Entry: Equatable, Sendable { var key, value: Obj }
    struct Field: Equatable, Sendable { var name: String; var value: Obj }

    var asStr: String? { if case .str(let s) = self { s } else { nil } }
    var asArray: [Obj]? { if case .array(let a) = self { a } else { nil } }
    var asInt: Int128? {
        switch self {
        case .int(let i): i
        case .bool(let b): b ? 1 : 0
        case .real(let f): Int128(exactly: f)
        default: nil
        }
    }
    var asBool: Bool? {
        switch self {
        case .bool(let b): b
        case .int(let i): i != 0
        default: nil
        }
    }

    /// A field of an object, or what a dictionary has under a string.
    func field(_ name: String) -> Obj? {
        switch self {
        case .object(_, let fields): fields.first { $0.name == name }?.value
        case .dict(let entries): entries.first { $0.key == .str(name) }?.value
        default: nil
        }
    }

    var className: String? { if case .object(let name, _) = self { name } else { nil } }
}

/// One archive, being read.
struct Archive {
    /// Anything deeper is garbage and reads as null.
    private static let maxDepth = 200

    private let plist: Bplist
    private let objects: [Int]
    private let root: Int
    /// How many more values may come of it. Each reference in an archive takes a byte or more, so a real one stays well
    /// below the first allowance. One whose objects share their parts again and again, built to blow up, does not.
    private(set) var budget: Int
    /// The objects on the way down to the one being read: one that is met again there reads as null.
    private var inside: Set<Int> = []

    init(_ bytes: ArraySlice<UInt8>, budget: Int? = nil) throws {
        plist = try Bplist(bytes)
        guard case .dict(let file) = try plist.value(plist.top) else { throw AxError.archive("not a dictionary") }
        guard let list = file.first(where: { $0.key == "$objects" }), case .array(let objects) = try plist.value(list.value) else {
            throw AxError.archive("no $objects")
        }
        guard let top = file.first(where: { $0.key == "$top" }), case .dict(let roots) = try plist.value(top.value),
            let root = roots.first(where: { $0.key == "root" }) ?? roots.first
        else { throw AxError.archive("no $top root") }
        self.objects = objects
        self.root = root.value
        self.budget = budget ?? bytes.count * 8 + 10_000
    }

    mutating func decode() throws -> Obj { try resolve(root, 0) }

    /// The class of the outermost object and those of its fields that are asked for. The others are not looked at.
    mutating func outline(_ names: [String]) throws -> (className: String, fields: [Obj])? {
        var value = try plist.value(root)
        if case .uid(let place) = value, objects.indices.contains(place) { value = try plist.value(objects[place]) }
        guard case .dict(let entries) = value else { return nil }
        return (try className(entries), try names.map { name in
            try entries.first { $0.key == name }.map { try resolve($0.value, 1) } ?? .null
        })
    }

    /// A value with others in it, and those of them that are read. They wait in a list and not on the stack: a task's has no more
    /// than 512 KB, and an archive may go 200 deep.
    private struct Open {
        let items: [Int]
        let depth: Int
        /// Which object it is, if it was referred to.
        var place: Int?
        var read: [Obj] = []
        let made: ([Obj]) -> Obj
    }
    private enum Begun { case whole(Obj), open(Open) }

    private mutating func resolve(_ object: Int, _ depth: Int) throws -> Obj {
        var open = [Open(items: [object], depth: depth) { $0[0] }]
        while true {
            let last = open.count - 1
            if open[last].read.count < open[last].items.count {
                switch try begin(open[last].items[open[last].read.count], open[last].depth) {
                case .whole(let value): open[last].read.append(value)
                case .open(let inner): open.append(inner)
                }
                continue
            }
            let done = open.removeLast()
            if let place = done.place { inside.remove(place) }
            let value = done.made(done.read)
            if open.isEmpty { return value }
            open[last - 1].read.append(value)
        }
    }

    private mutating func begin(_ object: Int, _ depth: Int) throws -> Begun {
        let value = try plist.value(object)
        if depth > Self.maxDepth { return .whole(.null) }
        guard budget > 0 else { throw AxError.archive("too many values for its size") }
        budget -= 1
        switch value {
        case .uid(let place):
            guard objects.indices.contains(place) else { return .whole(.null) }
            if case .string("$null") = try plist.value(objects[place]) { return .whole(.null) }
            guard inside.insert(place).inserted else { return .whole(.null) }
            return .open(Open(items: [objects[place]], depth: depth + 1, place: place) { $0[0] })
        case .bool(let b): return .whole(.bool(b))
        case .int(let i): return .whole(.int(i))
        case .real(let f): return .whole(.real(f))
        case .string(let s): return .whole(.str(s))
        case .data(let d): return .whole(.data(d))
        case .array(let items): return .open(Open(items: items, depth: depth + 1) { .array($0) })
        case .dict(let entries): return try instance(entries, depth)
        case .other: return .whole(.null)
        }
    }

    private func className(_ entries: [(key: String, value: Int)]) throws -> String {
        guard let named = entries.first(where: { $0.key == "$class" }), case .uid(let place) = try plist.value(named.value),
            objects.indices.contains(place), case .dict(let about) = try plist.value(objects[place]),
            let name = about.first(where: { $0.key == "$classname" }), case .string(let text) = try plist.value(name.value)
        else { return "" }
        return text
    }

    private func instance(_ entries: [(key: String, value: Int)], _ depth: Int) throws -> Begun {
        func items(_ key: String) throws -> [Int] {
            guard let list = entries.first(where: { $0.key == key }), case .array(let items) = try plist.value(list.value) else { return [] }
            return items
        }
        /// What stands under `key` is all there is to it.
        func only(_ key: String, orElse empty: Obj) -> Begun {
            guard let inner = entries.first(where: { $0.key == key }) else { return .whole(empty) }
            return .open(Open(items: [inner.value], depth: depth + 1) { $0[0] })
        }
        let name = try className(entries)
        switch name {
        case "NSDictionary", "NSMutableDictionary":
            let (keys, values) = (try items("NS.keys"), try items("NS.objects"))
            return .open(Open(items: keys + values, depth: depth + 1) { read in
                .dict(zip(read.prefix(keys.count), read.dropFirst(keys.count)).map { Obj.Entry(key: $0, value: $1) })
            })
        case "NSArray", "NSMutableArray", "NSSet", "NSMutableSet", "NSOrderedSet", "NSMutableOrderedSet":
            return .open(Open(items: try items("NS.objects"), depth: depth + 1) { .array($0) })
        case "NSString", "NSMutableString": return only("NS.string", orElse: .str(""))
        case "NSAttributedString", "NSMutableAttributedString": return only("NSString", orElse: .str(""))
        case "NSData", "NSMutableData": return only("NS.data", orElse: .null)
        default: break
        }
        let fields = entries.filter { $0.key != "$class" }
        return .open(Open(items: fields.map(\.value), depth: depth + 1) { read in
            let object = Obj.object(name, zip(fields, read).map { Obj.Field(name: $0.key, value: $1) })
            guard name == "NSValue" else { return object }
            if let n = object.field("NS.rectval")?.asStr.map(numbers), n.count == 4 { return .rect(Frame(x: n[0], y: n[1], w: n[2], h: n[3])) }
            if let n = object.field("NS.pointval")?.asStr.map(numbers), n.count == 2 { return .point(Point(x: n[0], y: n[1])) }
            return object
        })
    }
}

func decode(_ bytes: some Collection<UInt8>) throws -> Obj {
    var archive = try Archive(bytes as? ArraySlice<UInt8> ?? Array(bytes)[...])
    return try archive.decode()
}

/// The numbers in "{{x, y}, {w, h}}" or "{x, y}", as `NSValue` archives them.
func numbers(_ text: String) -> [Double] {
    text.unicodeScalars.split { !("0"..."9" ~= $0 || ".-+eE".unicodeScalars.contains($0)) }.compactMap { Double(String($0)) }.filter(\.isFinite)
}

/// A number as Rust writes it: no ".0", no exponent.
func plain(_ number: Double) -> String {
    if number.rounded() == number { return String(format: "%.0f", number) }
    let text = "\(number)"
    return text.contains("e") ? Decimal(string: text)?.description ?? text : text
}

/// Builds one archive the way `NSKeyedArchiver` lays it out.
struct ArchiveWriter {
    static let null = Plist.uid(0)
    private(set) var objects: [Plist] = [.string("$null")]
    private var classes: [String: Plist] = [:]

    /// Room for an object whose contents come later, with `fill`.
    mutating func reserve() -> Int {
        objects.append(.bool(false))
        return objects.count - 1
    }
    mutating func fill(_ place: Int, _ value: Plist) { objects[place] = value }

    /// Adds an object; what stands for it in others.
    mutating func add(_ value: Plist) -> Plist {
        objects.append(value)
        return .uid(objects.count - 1)
    }

    mutating func named(_ name: String) -> Plist {
        if let known = classes[name] { return known }
        let made = add(.dict([("$classname", .string(name)), ("$classes", .array([.string(name), .string("NSObject")]))]))
        classes[name] = made
        return made
    }

    func finish(_ root: Plist) -> [UInt8] {
        Plist.dict([
            ("$archiver", .string("NSKeyedArchiver")), ("$version", .int(100_000)), ("$top", .dict([("root", root)])), ("$objects", .array(objects)),
        ]).encoded()
    }
}

/// An archive of a bool, a number, a string or bytes.
func encodeScalar(_ value: Plist) -> [UInt8] {
    var writer = ArchiveWriter()
    let root = writer.add(value)
    return writer.finish(root)
}

func encodeData(_ bytes: some Collection<UInt8>) -> [UInt8] { encodeScalar(.data(bytes)) }

/// An archived dictionary of strings and numbers.
func encodeIntDict(_ entries: [(String, Int)]) -> [UInt8] {
    var writer = ArchiveWriter()
    let keys = entries.map { writer.add(.string($0.0)) }
    let values = entries.map { writer.add(.int($0.1)) }
    let named = writer.named("NSDictionary")
    let root = writer.add(.dict([("NS.keys", .array(keys)), ("NS.objects", .array(values)), ("$class", named)]))
    return writer.finish(root)
}

/// A parameter of a request.
enum Param: Equatable {
    case int(Int)
    case ints([Int])
    case point(Point)
}

/// An element as the phone names it: its process, and an id that is its own there.
public struct ObjectRef: Hashable, Sendable {
    public var pid: Int
    public var id: UInt64
    public var isApp: Bool
    public init(pid: Int, id: UInt64, isApp: Bool) { (self.pid, self.id, self.isApp) = (pid, id, isApp) }

    /// What tells it from others. The same element can be named once as an app and once not.
    struct Key: Hashable { var pid: Int; var id: UInt64 }
    var key: Key { Key(pid: pid, id: id) }
}

/// An archived `AXPTranslatorRequest`, with the keys its `encodeWithCoder:` writes.
func encodeRequest(_ type: Int, _ object: ObjectRef?, _ params: [(String, Param)], clientType: Int) -> [UInt8] {
    var writer = ArchiveWriter()
    let root = writer.reserve()
    // In questions for attributes the Rust core has the parts that change at a fixed width and never shares them.
    var fixed = false
    if params.count == 1, params[0].0 == "attributes", case .ints = params[0].1 { fixed = true }
    var translation = ArchiveWriter.null
    if let object {
        let id = Int128(object.id)
        let named = writer.add(fixed ? .own(Plist.wide(id)) : .int(id))
        translation = .dict([
            ("$class", writer.named("AXPTranslationObject")),
            ("bridgeDelegateToken", ArchiveWriter.null),
            ("didPopuldateAppInfo", .bool(false)), // sic
            ("isApplicationElement", fixed ? .own([object.isApp ? 0x09 : 0x08]) : .bool(object.isApp)),
            ("objectID", named),
            ("pid", fixed ? .own(Plist.wide(Int128(object.pid))) : .int(object.pid)),
            ("rawElementData", ArchiveWriter.null),
        ])
        translation = writer.add(translation)
    }
    var parameters = ArchiveWriter.null
    if !params.isEmpty {
        let keys = params.map { writer.add(.string($0.0)) }
        let values = params.map { _, value -> Plist in
            switch value {
            case .int(let i): return writer.add(.int(i))
            case .ints(let list):
                let items = list.map { writer.add(.int($0)) }
                let named = writer.named("NSArray")
                return writer.add(.dict([("NS.objects", .array(items)), ("$class", named)]))
            case .point(let at):
                let text = writer.add(.string("{\(plain(at.x)), \(plain(at.y))}"))
                let named = writer.named("NSValue")
                return writer.add(.dict([("NS.pointval", text), ("NS.special", .int(1)), ("$class", named)]))
            }
        }
        let named = writer.named("NSDictionary")
        parameters = writer.add(.dict([("NS.keys", .array(keys)), ("NS.objects", .array(values)), ("$class", named)]))
    }
    writer.fill(root, .dict([
        ("requestType", .int(type)), ("attributeType", .int(0)), ("actionType", .int(0)), ("clientType", .int(clientType)),
        ("translation", translation), ("parameters", parameters), ("$class", writer.named("AXPTranslatorRequest")),
    ]))
    return writer.finish(.uid(root))
}
