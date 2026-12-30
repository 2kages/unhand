import Foundation
import PhoneBytes
import Testing
@testable import PhoneAX

typealias Pipe = PhoneBytes.Pipe

/// A made-up phone at the other end of the line. It shakes hands by itself; `answer` gets every other message it is sent.
final class Phone: @unchecked Sendable {
    typealias Answer = (Phone, DtxFrame) async throws -> Void

    let line: Pipe
    /// Every message it was sent.
    let got = Monitor<[DtxFrame]>([])
    private var lastId: UInt32 = 100
    private var reading: Task<Void, Never>?

    /// The phone, and our end of the line to it.
    static func new(_ answer: @escaping Answer = { _, _ in }) -> (Phone, Pipe) {
        let (ours, theirs) = Pipe.pair()
        let phone = Phone(theirs)
        phone.reading = Task {
            let reader = DtxReader(theirs)
            while let frame = try? await reader.next() {
                phone.got.with { $0.append(frame) }
                if frame.selector == "deviceAPIVersion" {
                    try? await theirs.write(Data(reply(frame, .int(7))))
                } else {
                    try? await answer(phone, frame)
                }
            }
        }
        return (phone, ours)
    }

    private init(_ line: Pipe) { self.line = line }

    /// One that answers each question for attributes with what `answer` gives, each after its delay.
    static func tree(_ answer: @escaping (ObjectRef, [Int]) -> [(Duration, [UInt8])]) -> (Phone, Pipe) {
        new { phone, frame in
            guard let (object, attributes) = frame.question else { return }
            for (delay, body) in answer(object, attributes) {
                if delay > .zero { try await Task.sleep(for: delay) }
                try await phone.send(body)
            }
        }
    }

    /// An answer, or a message nobody asked for.
    func send(_ body: [UInt8], id: UInt32? = nil, expectsReply: Bool = false) async throws {
        lastId += 1
        try await line.write(Data(invocation(id ?? lastId, "processDataFromRemoteDevice:", [encodeData(body)], expectsReply: expectsReply)))
    }

    /// How often it was told that its screen reader is not needed any more.
    var stops: Int {
        got.with { $0.filter { $0.selector == "clientNeedsAccessibility:" && (try? decode($0.aux[0])) == .bool(false) }.count }
    }

    /// Waits until it was sent what `take` looks for.
    func until<T>(_ take: @escaping ([DtxFrame]) -> T?) async throws -> T {
        try #require(try await got.wait(until: .now + .seconds(5)) { take($0) })
    }
}

extension DtxFrame {
    /// The request in it.
    var request: Obj? {
        guard selector == "processDataFromHost:", let first = aux.first, case .data(let inner) = try? decode(first) else { return nil }
        return try? decode(inner)
    }
    /// The element and the attributes it asks for.
    var question: (ObjectRef, [Int])? {
        guard let request, request.field("requestType") == .int(5), let object = request.field("translation").flatMap(objectRef) else { return nil }
        return (object, request.field("parameters")?.field("attributes")?.asArray?.compactMap { $0.asInt.map { Int($0) } } ?? [])
    }
}

/// A line that takes no more after some writes: they wait, as on a connection whose other side does not read.
final class Stalling: ByteStream, @unchecked Sendable {
    private let line: Pipe
    private let left: Monitor<Int>
    private let closed = Monitor(false)

    init(_ line: Pipe, after writes: Int) { (self.line, left) = (line, Monitor(writes)) }

    func read(upTo max: Int) async throws -> Data { try await line.read(upTo: max) }
    func write(_ data: Data) async throws {
        if left.with({ $0 -= 1; return $0 >= 0 }) { return try await line.write(data) }
        _ = try await closed.wait(until: .now + .seconds(60)) { $0 ? true : nil }
        throw Failure("closed")
    }
    func close() {
        closed.with { $0 = true }
        line.close()
    }
}

// MARK: What the phone answers

extension ArchiveWriter {
    mutating func instance(_ name: String, _ fields: [(String, Plist)]) -> Plist { add(.dict(fields + [("$class", named(name))])) }
    mutating func element(_ object: ObjectRef) -> Plist {
        let id = add(.int(Int128(object.id)))
        return instance("AXPTranslationObject", [("isApplicationElement", .bool(object.isApp)), ("objectID", id), ("pid", .int(object.pid))])
    }
    mutating func list(_ items: [Plist]) -> Plist { instance("NSArray", [("NS.objects", .array(items))]) }
    mutating func table(_ entries: [(Plist, Plist)]) -> Plist {
        let entries = entries.map { (add($0), add($1)) }
        return instance("NSDictionary", [("NS.keys", .array(entries.map(\.0))), ("NS.objects", .array(entries.map(\.1)))])
    }
}

/// An `AXPTranslatorResponse`.
func response(
    _ type: Plist, error: Int = 0, notification: Int = 0, about: ObjectRef? = nil, more: [(String, Plist)] = [],
    result: (inout ArchiveWriter) -> Plist = { _ in ArchiveWriter.null }
) -> [UInt8] {
    var writer = ArchiveWriter()
    var fields: [(String, Plist)] = [("associatedRequestType", type), ("notification", .int(notification)), ("error", .int(error))]
    fields.append(("associatedTranslationObject", about.map { writer.element($0) } ?? ArchiveWriter.null))
    fields.append(("resultData", result(&writer)))
    let root = writer.instance("AXPTranslatorResponse", fields + more)
    return writer.finish(root)
}

/// The attributes of `object`, those of them that are given.
func attributes(
    _ object: ObjectRef, _ label: String? = nil, type: Int? = nil, traits: UInt64? = nil, rawValue: String? = nil,
    children: [ObjectRef] = [], order: [ObjectRef] = []
) -> [UInt8] {
    response(.int(Request.attributes), about: object) { writer in
        var entries: [(Plist, Plist)] = []
        if let label { entries.append((.int(Attr.label), .string(label))) }
        if let type { entries.append((.int(Attr.automationType), .int(type))) }
        if let traits { entries.append((.int(Attr.traits), .int(Int128(traits)))) }
        if let rawValue { entries.append((.int(Attr.rawValue), .string(rawValue))) }
        if !children.isEmpty { entries.append((.int(Attr.children), writer.list(children.map { writer.element($0) }))) }
        if !order.isEmpty { entries.append((.int(Attr.navigationOrder), writer.list(order.map { writer.element($0) }))) }
        return writer.table(entries)
    }
}

func unreadable(_ object: ObjectRef, _ error: Int = -25212) -> [UInt8] { response(.int(Request.attributes), error: error, about: object) }

/// An answer that is itself an element: the app in front, or the one at a point.
func names(_ type: Int, _ object: ObjectRef) -> [UInt8] { response(.int(type)) { $0.element(object) } }

/// Lists that each hold the next one twice, `levels` deep: 2^`levels` values out of a few hundred bytes.
func bomb(_ writer: inout ArchiveWriter, _ levels: Int = 60) -> Plist {
    var inner = writer.add(.string("leaf"))
    for _ in 0..<levels { inner = writer.list([inner, inner]) }
    return inner
}

extension Session {
    /// Over a line to a made-up phone, with a little time.
    static func to(_ line: ByteStream, requestTimeout: Duration = requestTimeout) async throws -> Session {
        try await connect(line, .seconds(5), requestTimeout: requestTimeout)
    }
}

/// What `work` throws, and how long it took.
func thrown(_ work: () async throws -> some Any) async -> (error: AxError?, took: Duration) {
    let started = Instant.now
    do {
        _ = try await work()
        return (nil, started.duration(to: .now))
    } catch {
        return (error as? AxError, started.duration(to: .now))
    }
}
