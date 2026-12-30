// Ported from iphone-control, crates/ictl-ax/src/session.rs,
// Copyright (c) 2026 iphone-control contributors, MIT (ios/licenses/iphone-control-MIT.txt).
//
// A conversation with the phone's screen reader: the handshake that Xcode 27's Device Hub does, then requests, one at a time.
//
// The handshake matters. The phone asks for `hostAPIVersion` and wants every message acknowledged; whoever does not answer gets
// one tree and nothing more. Answering as Xcode does (7), acknowledging, and waiting for `deviceAPIVersion` before
// `clientNeedsAccessibility:` keeps it answering.

import Foundation
import PhoneBytes

/// What the phone can be asked: the cases of `-[AXPTranslator processTranslatorRequest:]`.
enum Request {
    /// An app by its process (`pid`).
    static let appObject = 1
    static let attribute = 2
    static let frontmostApp = 4
    /// Several attributes of an element (`attributes`).
    static let attributes = 5
    /// The element at a point of the screen (`point`, `displayId`).
    static let hitTest = 6
    /// Never asked for: the phone closes the connection. It sends such trees by itself.
    static let treeDump = 11

    static func name(_ type: Int) -> String {
        switch type {
        case appObject: "app_object"
        case attribute: "attribute"
        case frontmostApp: "frontmost_app"
        case attributes: "attributes"
        case treeDump: "tree_dump"
        default: "request(\(type))"
        }
    }
}

/// An `AXPTranslatorResponse`.
struct Response {
    static let className = "AXPTranslatorResponse"
    var type = 0
    var notification = 0
    var error = 0
    var object: ObjectRef?
    var result = Obj.null

    init?(_ obj: Obj) {
        guard obj.className == Self.className else { return nil }
        func number(_ name: String) -> Int { Int(truncatingIfNeeded: obj.field(name)?.asInt ?? 0) }
        (type, notification, error) = (number("associatedRequestType"), number("notification"), number("error"))
        object = obj.field("associatedTranslationObject").flatMap(objectRef)
        result = obj.field("resultData") ?? .null
    }
}

/// Why a walk ended before it had seen everything.
public enum WalkCutoff: Sendable {
    case elementLimit, timeout, depthLimit
    /// An element that is still there could not be read.
    case unreadable
}

struct KeyboardKey: Equatable {
    var label = ""
    var userInputLabels: [String] = []
}

/// The keyboard's space and return keys.
struct KeyboardKeys: Equatable {
    var space: KeyboardKey?
    var submit: KeyboardKey?

    init() {}

    /// From the keys in their order on the keyboard.
    init(_ elements: [Element]) {
        func isKey(_ e: Element) -> Bool { Node.kind(e) == "Key" }
        func key(_ e: Element) -> KeyboardKey { KeyboardKey(label: e.label, userInputLabels: e.userInputLabels) }
        guard let at = elements.firstIndex(where: { isKey($0) && $0.identifier == "space" }) else { return }
        let after = elements[(at + 1)...]
        space = key(elements[at])
        submit = (after.first { isKey($0) && Self.returnKeys.contains($0.identifier) }
            ?? after.last { isKey($0) && (!$0.identifier.isEmpty || $0.label.unicodeScalars.count > 1) }).map(key)
    }

    private static let returnKeys: Set = [
        "Search", "Return", "Go", "Send", "Done", "Next", "Join", "Route", "Continue", "Google", "Yahoo", "EmergencyCall",
    ]
}

public final class Session: Sendable {
    /// The service's name in the phone's list.
    public static let service = "com.apple.accessibility.axAuditDaemon.remoteAXService"

    /// What Xcode 27 answers when the phone asks for `hostAPIVersion`.
    private static let hostVersion = 7
    /// The kind of client Xcode says it is: one that reads trees the phone keeps.
    static let clientType = 2
    /// An answer takes 5 to 60 ms, but an app that is busy (starting, say) can hold it up for 2 to 4 s.
    static let requestTimeout = Duration.seconds(4)
    /// A connection that takes nothing for so long is dead.
    private static let writeTimeout = Duration.seconds(5)
    /// Requests that are out at once in a walk. One at a time, a walk over 57 elements took 2.5 s. More than these would only
    /// fill the queue of the phone's screen reader.
    static let batch = 12
    /// How many of the last children are looked at for the keyboard.
    private static let keyboardTail = 16

    private let wire: Wire
    private let requestTimeout: Duration

    private init(_ wire: Wire, _ requestTimeout: Duration) { (self.wire, self.requestTimeout) = (wire, requestTimeout) }

    /// Only the connection ends here. To have the phone's screen reader stop, `close` is needed.
    deinit { wire.stream.close() }

    /// Shakes hands over a new connection to the service, within `wait`. The connection is the session's from here on.
    public static func connect(_ stream: ByteStream, _ wait: Duration) async throws -> Session {
        try await connect(stream, wait, requestTimeout: requestTimeout)
    }

    static func connect(_ stream: ByteStream, _ wait: Duration, requestTimeout: Duration) async throws -> Session {
        let wire = Wire(stream)
        let deadline = wire.opened + wait
        func late(_ phase: TimeoutPhase) -> TimeoutDetail { wire.detail("deviceAPIVersion", phase, since: wire.opened, wait) }
        func send(_ bytes: [UInt8]) async throws {
            guard try await wire.send(bytes, until: deadline) else { throw AxError.io("writing \(late(.write))") }
        }
        do {
            let reader = DtxReader(stream)
            let able = encodeIntDict([("com.apple.private.DTXBlockCompression", 0), ("com.apple.private.DTXConnection", 1)])
            try await send(invocation(1, "_notifyOfPublishedCapabilities:", [able]))
            try await send(invocation(2, "deviceAPIVersion", expectsReply: true))
            while true {
                guard let frame = try await wire.before(deadline, { try await reader.next() }) else { throw AxError.timeout(late(.reply)) }
                wire.state.with { $0.lastFrame = .now }
                if let answer = answer(frame) { try await send(answer) }
                if frame.identifier == 2, frame.conversation % 2 == 1 { break }
            }
            // It answers only a client that needs accessibility.
            try await send(invocation(3, "clientNeedsAccessibility:", [encodeScalar(.bool(true))]))
            Task { await listen(reader, wire) }
            return Session(wire, requestTimeout)
        } catch {
            stream.close()
            throw error
        }
    }

    /// What a message that wants a reply gets.
    private static func answer(_ frame: DtxFrame) -> [UInt8]? {
        guard frame.expectsReply else { return nil }
        return reply(frame, frame.selector == "hostAPIVersion" ? .int(hostVersion) : nil)
    }

    /// Takes in what the phone sends, until the connection ends.
    private static func listen(_ reader: DtxReader, _ wire: Wire) async {
        while let frame = try? await reader.next() {
            wire.state.with { $0.lastFrame = .now }
            // Every message that wants it is acknowledged, also those nobody here has a use for.
            if let answer = answer(frame) {
                guard (try? await wire.send(answer, until: .now + writeTimeout)) == true else { break }
            }
            // Whenever the screen changes the phone sends its whole tree. With no request out that is not even looked at, and with
            // one out only its head is, so that it costs as little as it can.
            guard frame.selector == "processDataFromRemoteDevice:", wire.state.with({ $0.answers != nil }),
                let first = frame.aux.first, case .data(let inner) = try? decode(first), var archive = try? Archive(inner),
                let head = try? archive.outline(["associatedRequestType", "notification"]), head.className == Response.className,
                head.fields[0].asInt != Int128(Request.treeDump), head.fields[1].asInt ?? 0 == 0
            else { continue }
            wire.state.with { $0.decoded += 1 }
            guard let response = (try? archive.decode()).flatMap(Response.init), response.result.field("treeDump")?.asArray == nil else { continue }
            wire.state.with { $0.answers?.append(response) }
        }
        wire.state.with { $0.isClosed = true }
        wire.stream.close()
    }

    /// Whether it is of no more use: the connection ended, or a request stopped halfway.
    public var isClosed: Bool { wire.state.with { $0.isOver } }

    /// Tells the phone that its screen reader is not needed any more, and ends the connection. Without that it goes on reading the
    /// whole screen whenever something changes there, with nobody connected, and the phone gets hot. So it is also said when the
    /// task that asks for it is cancelled.
    public func close() async { await close(within: .seconds(1)) }

    func close(within budget: Duration) async {
        let first = wire.state.with { state in
            defer { state.isAbandoned = true }
            return !state.isAbandoned
        }
        // Otherwise half a request may be on its way: nothing more is written.
        if first, budget > .zero {
            let stop = invocation(wire.nextId(), "clientNeedsAccessibility:", [encodeScalar(.bool(false))])
            let deadline = Instant.now + min(budget, .seconds(1))
            await Task { [wire] in _ = try? await wire.send(stop, until: deadline) }.value
        }
        wire.stream.close()
    }

    // MARK: One request

    func request(_ type: Int, _ object: ObjectRef? = nil, _ params: [(String, Param)] = []) async throws -> Response {
        try await requestWithin(type, object, params, requestTimeout)
    }

    /// A request answered within `budget`. Answers to others, that came too late for them, are passed over, and so are those that
    /// `accept` does not take.
    func requestWithin(
        _ type: Int, _ object: ObjectRef?, _ params: [(String, Param)], _ budget: Duration, accept: (Response) -> Bool = { _ in true }
    ) async throws -> Response {
        let (started, op) = (Instant.now, Request.name(type))
        let deadline = started + budget
        if let phase = try await enter(type, until: deadline) { throw AxError.timeout(wire.detail(op, phase, since: started, budget)) }
        var whole = false
        defer { leave(whole) }
        let body = encodeData(encodeRequest(type, object, params, clientType: Self.clientType))
        _ = try await send(invocation(wire.nextId(), "processDataFromHost:", [body]), 0, op, since: started, until: deadline)
        var skipped = 0
        while true {
            guard let r = try await wire.answer(until: deadline) else {
                // It was written whole, so the connection is good. But a late answer to it could be taken for that to the next one of
                // its type.
                wire.state.with { _ = $0.stale.insert(type) }
                whole = true
                throw AxError.timeout(wire.detail(op, .reply, since: started, budget, skipped))
            }
            if r.type == type, object == nil || r.object == nil || r.object?.key == object?.key, accept(r) {
                whole = true
                guard r.error == 0 else { throw AxError.protocol("request type \(type) failed: error \(r.error)") }
                return r
            }
            skipped += 1
        }
    }

    /// The app in front.
    public func frontmostAppWithin(_ budget: Duration) async throws -> ObjectRef {
        let r = try await requestWithin(Request.frontmostApp, nil, [], min(budget, requestTimeout))
        guard let app = objectRef(r.result) else { throw AxError.protocol("no frontmost app") }
        return app
    }

    /// The app of process `pid`, in front or not.
    public func appObjectWithin(_ pid: Int, _ budget: Duration) async throws -> ObjectRef {
        let r: Response
        do {
            // An answer that names another process belongs to an earlier question. One that names none is an answer.
            r = try await requestWithin(Request.appObject, nil, [("pid", .int(pid))], min(budget, requestTimeout)) {
                $0.error != 0 || (objectRef($0.result)?.pid ?? pid) == pid
            }
        } catch AxError.protocol(let why) {
            throw AxError.protocol("no application element for pid \(pid) (\(why))")
        }
        guard let app = objectRef(r.result) else { throw AxError.protocol("no application element for pid \(pid)") }
        return app
    }

    /// The element on top at a point of the screen, whichever process draws it. nil: the phone finds none there. `display`: a
    /// phone that folds answers for its first display, the outer one, unless told. No element is named in the request: with an app
    /// named by its process the phone answers error 7.
    func elementAtWithin(_ at: Point, display: Int?, _ budget: Duration) async throws -> ObjectRef? {
        let params = [("point", Param.point(at))] + (display.map { [("displayId", .int($0))] } ?? [])
        do {
            return objectRef(try await requestWithin(Request.hitTest, nil, params, min(budget, requestTimeout)).result)
        } catch AxError.protocol {
            return nil
        }
    }

    /// Some attributes of one element. nil: it is gone or could not be read.
    public func elementAttrsWithin(_ object: ObjectRef, _ attributes: [Int], _ budget: Duration) async throws -> Element? {
        try await walk(object, 1, budget, 0, attributes).elements.first
    }

    // MARK: Many at once

    /// `root` and the elements under it in reading order, at most `limit`, within `budget`. Those with one of the traits in
    /// `prune` are listed but not looked into. `cutoff`: why it is not all; nil: it is.
    ///
    /// This is how the screen is read. By itself the phone sends a tree only when another app comes to the front.
    public func walkReport(
        _ root: ObjectRef, limit: Int, budget: Duration, prune: UInt64 = 0
    ) async throws -> (elements: [Element], cutoff: WalkCutoff?) {
        try await walk(root, limit, budget, prune, Attr.walk)
    }

    /// The same without `root` itself, whose children then have no parent. Throws if `root` could not be read.
    func walkChildrenReport(
        _ root: ObjectRef, limit: Int, budget: Duration, prune: UInt64 = 0
    ) async throws -> (elements: [Element], cutoff: WalkCutoff?) {
        let (all, cutoff) = try await walk(root, limit + 1, budget, prune, Attr.walk)
        if all.isEmpty, cutoff == .unreadable { throw AxError.protocol("unreadable root element for pid \(root.pid)") }
        let under = all.dropFirst().map { e in
            var e = e
            e.parent = e.parent.flatMap { $0 > 0 ? $0 - 1 : nil }
            return e
        }
        return (under, cutoff)
    }

    /// An element still to be asked about.
    private struct Step {
        var object: ObjectRef
        var depth: Int
        var parent: ObjectRef?
        /// It is asked for `navigationOrder`, having no children otherwise.
        var aside = false
    }

    /// Requests that are out, by the elements they are about.
    private struct Pending<About> {
        private var out: [(object: ObjectRef, about: About)] = []
        var count: Int { out.count }
        var isEmpty: Bool { out.isEmpty }
        func contains(_ object: ObjectRef) -> Bool { out.contains { $0.object.key == object.key } }
        mutating func insert(_ object: ObjectRef, _ about: About) { out.append((object, about)) }
        /// An answer that does not say what it is about belongs to the oldest: they come in order.
        mutating func take(_ object: ObjectRef?) -> (object: ObjectRef, about: About)? {
            guard let object else { return out.isEmpty ? nil : out.removeFirst() }
            return out.firstIndex { $0.object.key == object.key }.map { out.remove(at: $0) }
        }
    }

    private func question(_ object: ObjectRef, _ attributes: [Int]) -> [UInt8] {
        let body = encodeRequest(Request.attributes, object, [("attributes", .ints(attributes))], clientType: Self.clientType)
        return invocation(wire.nextId(), "processDataFromHost:", [encodeData(body)])
    }

    private func walk(
        _ root: ObjectRef, _ limit: Int, _ budget: Duration, _ prune: UInt64, _ attributes: [Int]
    ) async throws -> (elements: [Element], cutoff: WalkCutoff?) {
        if isClosed { throw AxError.closed }
        if limit == 0 { return ([], .elementLimit) }
        let op = Request.name(Request.attributes)
        let deadline = Instant.now + budget
        if try await enter(Request.attributes, until: deadline) != nil { return ([], .timeout) }
        // Left with requests out, the session is given up: late answers would be taken for those of the next walk.
        var whole = false
        defer { leave(whole) }

        var read: [ObjectRef.Key: (Element, [ObjectRef])] = [:]
        var seen: Set = [root.key]
        var ahead = [Step(object: root, depth: 0)]
        var asides: [Step] = []
        var besides: Set<ObjectRef.Key> = [] // whose children came from an aside
        var missing: [(parent: ObjectRef, child: ObjectRef)] = []
        var cutoff: WalkCutoff?
        var pending = Pending<Step>()
        var firsts = 0 // of those pending, the ones that are no asides
        var full = false
        var skipped = 0

        func follow(_ children: [ObjectRef], of step: Step) {
            for child in children where seen.insert(child.key).inserted {
                ahead.append(Step(object: child, depth: step.depth + 1, parent: step.object))
            }
        }
        /// Some apps have children only in VoiceOver's order. That is asked for only where it is likely, as it takes the phone long.
        func needsAside(_ e: Element, _ depth: Int) -> Bool {
            limit > 1 && attributes.contains(Attr.children) && !attributes.contains(Attr.navigationOrder)
                && (depth == 0 || e.traits & TraitBit.remoteHost != 0 || ["WebView", "Keyboard"].contains(Node.kind(e)))
        }
        func process(_ r: Response) {
            guard r.type == Request.attributes, let (object, step) = pending.take(r.object) else {
                skipped += 1
                return
            }
            skipped = 0
            if !step.aside { firsts -= 1 }
            guard r.error == 0 else {
                if let parent = step.parent { missing.append((parent, object)) } else { cutoff = cutoff ?? .unreadable }
                return
            }
            let (e, children) = element(object, r.result, depth: step.depth)
            if step.aside {
                if !children.isEmpty {
                    besides.insert(object.key)
                    follow(children, of: step)
                    read[object.key]?.1 = children
                }
                return
            }
            read[object.key] = (e, children)
            if step.depth > 0, e.traits & prune != 0 { return }
            if step.depth >= 40 {
                if !children.isEmpty { cutoff = cutoff ?? .depthLimit }
            } else if children.isEmpty, needsAside(e, step.depth) {
                var aside = step
                aside.aside = true
                asides.append(aside)
            } else {
                follow(children, of: step)
            }
        }

        var cut = false // with requests out
        while true {
            if .now >= deadline {
                if !pending.isEmpty || !ahead.isEmpty || !asides.isEmpty { cutoff = cutoff ?? .timeout }
                cut = !pending.isEmpty
                break
            }
            if !full {
                var (bytes, sent) = ([UInt8](), 0)
                func ask(_ step: Step, _ attributes: [Int]) {
                    bytes += question(step.object, attributes)
                    pending.insert(step.object, step)
                    sent += 1
                }
                if read.count >= limit, !ahead.isEmpty {
                    cutoff = .elementLimit
                    full = true
                } else {
                    // Asides add no element. With the limit reached they still tell whether there would be more. They wait while
                    // what is out will reach the limit anyway.
                    if read.count + firsts < limit || ahead.isEmpty {
                        let some = min(asides.count, max(0, Self.batch - pending.count))
                        for step in asides.prefix(some) { ask(step, [Attr.navigationOrder]) }
                        asides.removeFirst(some)
                    }
                    let some = min(ahead.count, max(0, Self.batch - pending.count), max(0, limit - read.count - firsts))
                    for step in ahead.prefix(some) { ask(step, attributes) }
                    ahead.removeFirst(some)
                    firsts += some
                }
                if sent > 0, try await !send(bytes, sent, op, until: deadline, orStop: !read.isEmpty) {
                    cutoff = cutoff ?? .timeout
                    cut = true
                    break
                }
            }
            if pending.isEmpty { break }
            let started = Instant.now
            let patience = requestTimeout + .milliseconds(20) * pending.count
            guard let first = try await answer(op, since: started, patience, until: deadline, skipped) else {
                cutoff = cutoff ?? .timeout
                cut = true
                break
            }
            process(first)
            // Those that are here already, so that all their children are asked about at once.
            while !pending.isEmpty, let more = wire.heldAnswer() { process(more) }
        }

        // An error alone does not tell an element that is gone from one that cannot be read. If its parent does not list it any more,
        // it is gone, and nothing is missing.
        if cutoff == nil, !missing.isEmpty {
            var again = Pending<Void>()
            var bytes: [UInt8] = []
            for (parent, _) in missing where !again.contains(parent) {
                bytes += question(parent, besides.contains(parent.key) ? [Attr.children, Attr.navigationOrder] : attributes)
                again.insert(parent, ())
            }
            var fresh: [ObjectRef: [ObjectRef]] = [:]
            cut = try await !send(bytes, again.count, op, until: deadline, orStop: true)
            let started = Instant.now
            let patience = requestTimeout + .milliseconds(20) * again.count
            var skipped = 0
            while !cut, !again.isEmpty {
                guard let r = try await answer(op, since: started, patience, until: deadline, skipped) else {
                    cut = true
                    break
                }
                guard r.type == Request.attributes, let (object, _) = again.take(r.object) else {
                    skipped += 1
                    continue
                }
                if r.error == 0 { fresh[object] = element(object, r.result, depth: 0).1 }
            }
            let gone = missing.allSatisfy { parent, child in
                fresh[parent].map { children in !children.contains(child) && children.allSatisfy { seen.contains($0.key) } } ?? false
            }
            cutoff = cut ? .timeout : gone ? nil : .unreadable
        }
        whole = !cut
        return (assemble(root, read), cutoff)
    }

    /// Asks about a few elements at once. Those that could not be read are left out; the order stays.
    private func batch(_ objects: ArraySlice<ObjectRef>, _ attributes: [Int], until deadline: Instant) async throws -> [(Element, [ObjectRef])] {
        if objects.isEmpty { return [] }
        let op = Request.name(Request.attributes)
        if let phase = try await enter(Request.attributes, until: deadline) { throw AxError.timeout(wire.detail(op, phase, since: .now, .zero)) }
        var whole = false
        defer { leave(whole) }
        var pending = Pending<Int>()
        var bytes: [UInt8] = []
        for (place, object) in objects.enumerated() where !pending.contains(object) {
            bytes += question(object, attributes)
            pending.insert(object, place)
        }
        _ = try await send(bytes, pending.count, op, until: deadline)
        var found: [Int: (Element, [ObjectRef])] = [:]
        let started = Instant.now
        let patience = requestTimeout + .milliseconds(20) * pending.count
        var skipped = 0
        while !pending.isEmpty {
            guard let r = try await answer(op, since: started, patience, until: deadline, skipped) else {
                throw AxError.timeout(wire.detail(op, .reply, since: started, patience, skipped))
            }
            guard r.type == Request.attributes, let (object, place) = pending.take(r.object) else {
                skipped += 1
                continue
            }
            if r.error == 0 { found[place] = element(object, r.result, depth: 1) }
        }
        whole = true
        return found.sorted { $0.key < $1.key }.map(\.value)
    }

    /// The keyboard's space and return keys, without a walk over the whole screen: they are among the last children of the app, or of
    /// a view there that hosts the keyboard.
    func keyboardKeysWithin(_ app: ObjectRef, _ budget: Duration) async throws -> KeyboardKeys {
        let deadline = Instant.now + budget
        let children = try await batch([app], [Attr.children, Attr.navigationOrder], until: deadline).first?.1 ?? []
        let last = try await batch(children.suffix(Self.keyboardTail), Attr.keyboardKey, until: deadline)
        let keys = KeyboardKeys(last.map(\.0))
        if keys.space != nil { return keys }
        for (e, inside) in last.reversed() where Node.kind(e) == "Keyboard" || e.traits & TraitBit.remoteHost != 0 || inside.count >= 8 {
            let keys = KeyboardKeys(try await batch(inside.suffix(Self.keyboardTail), Attr.keyboardKey, until: deadline).map(\.0))
            if keys.space != nil { return keys }
        }
        return KeyboardKeys()
    }

    // MARK: What they share

    /// Waits for its turn: one request, or one walk, at a time. What it returns kept it from getting in; nil: it is in and has to
    /// `leave`.
    private func enter(_ type: Int, until deadline: Instant) async throws -> TimeoutPhase? {
        enum Way { case open, stale }
        let way = try await wire.state.wait(until: deadline) { state -> Way? in
            if state.isOver { throw AxError.closed }
            if state.isBusy { return nil }
            if state.stale.contains(type) { return .stale }
            state.isBusy = true
            state.answers = []
            return .open
        }
        switch way {
        case nil: return .lock
        case .stale:
            wire.abandon()
            throw AxError.closed
        case .open:
            if .now < deadline { return nil }
            leave(true)
            return .budget
        }
    }

    /// `whole`: nothing of it is left on the connection. If something is (it was cancelled, or writing failed), nobody knows any more
    /// what comes next there, and the session is given up.
    private func leave(_ whole: Bool) {
        wire.state.with { ($0.isBusy, $0.answers) = (false, nil) }
        if !whole { wire.abandon() }
    }

    /// Writes `count` requests. False, if `orStop`: the caller's own time was up first.
    private func send(
        _ bytes: [UInt8], _ count: Int, _ op: String, since started: Instant = .now, until deadline: Instant, orStop: Bool = false
    ) async throws -> Bool {
        let patience = Instant.now + Self.writeTimeout + .milliseconds(5) * count
        let end = min(patience, deadline)
        if try await wire.send(bytes, until: end) { return true }
        if orStop, deadline <= patience { return false }
        throw AxError.io("writing \(wire.detail(op, .write, since: started, max(.zero, started.duration(to: end))))")
    }

    /// The next answer of a batch. nil: the caller's own time was up. Throws if the phone lets it wait longer than `patience`.
    private func answer(
        _ op: String, since started: Instant, _ patience: Duration, until deadline: Instant, _ skipped: Int
    ) async throws -> Response? {
        let end = started + patience
        if let r = try await wire.answer(until: min(end, deadline)) { return r }
        if deadline <= end { return nil }
        throw AxError.timeout(wire.detail(op, .reply, since: started, patience, skipped))
    }
}

/// The connection and what is known about it, shared by a session and the task that listens.
private final class Wire: Sendable {
    struct State {
        /// Answers to the request that is out; nil: none is.
        var answers: [Response]?
        /// The connection ended.
        var isClosed = false
        /// It is given up: `close`, or a request that stopped halfway.
        var isAbandoned = false
        var isOver: Bool { isClosed || isAbandoned }
        var isBusy = false
        var isWriting = false
        /// Types of requests that were not answered in time.
        var stale: Set<Int> = []
        var nextId: UInt32 = 4
        var lastFrame: Instant?
        /// How many messages were read in full. For the tests.
        var decoded = 0
    }

    let stream: ByteStream
    let opened = Instant.now
    let state = Monitor(State())

    init(_ stream: ByteStream) { self.stream = stream }

    func nextId() -> UInt32 {
        state.with { state in
            defer { state.nextId &+= 1 }
            return state.nextId
        }
    }

    func abandon() {
        // Not a second time: `close` may still have its last word to say.
        let first = state.with { state in
            defer { state.isAbandoned = true }
            return !state.isAbandoned
        }
        if first { stream.close() }
    }

    /// What `work` on the connection gives, or nil at `deadline`. Then, or when cancelled, the connection is closed, which is what
    /// ends reading and writing for certain.
    func before<T>(_ deadline: Instant, _ work: () async throws -> T) async throws -> T? {
        let timer = Task { [stream] in
            try await Task.sleep(until: deadline, clock: .suspending)
            stream.close()
        }
        defer { timer.cancel() }
        do {
            let done = try await withTaskCancellationHandler(operation: work) { stream.close() }
            return .now < deadline ? done : nil
        } catch {
            try Task.checkCancellation()
            if .now >= deadline { return nil }
            throw error as? AxError ?? AxError.io("\(error)")
        }
    }

    /// False: it did not go out by `deadline`.
    func send(_ bytes: [UInt8], until deadline: Instant) async throws -> Bool {
        let turn = try await state.wait(until: deadline) { state -> Bool? in
            if state.isWriting { return nil }
            state.isWriting = true
            return true
        }
        guard turn != nil else { return false }
        defer { state.with { $0.isWriting = false } }
        return try await before(deadline) { try await stream.write(Data(bytes)) } != nil
    }

    /// The next answer to the request that is out; nil: none by `deadline`.
    func answer(until deadline: Instant) async throws -> Response? {
        try await state.wait(until: deadline) { state in
            if let first = Self.first(&state) { return first }
            if state.isOver { throw AxError.closed }
            return nil
        }
    }

    /// One that is here already.
    func heldAnswer() -> Response? { state.with(Self.first) }

    private static func first(_ state: inout State) -> Response? {
        state.answers?.isEmpty == false ? state.answers?.removeFirst() : nil
    }

    func detail(_ op: String, _ phase: TimeoutPhase, since started: Instant, _ budget: Duration, _ skipped: Int = 0) -> TimeoutDetail {
        let now = Instant.now
        return TimeoutDetail(
            op: op, phase: phase, waited: started.duration(to: now), budget: budget, skippedReplies: skipped, sessionAge: opened.duration(to: now),
            sinceLastFrame: state.with { $0.lastFrame }.map { $0.duration(to: now) })
    }
}

extension Session {
    /// For the tests.
    var decoded: Int { wire.state.with { $0.decoded } }
}
