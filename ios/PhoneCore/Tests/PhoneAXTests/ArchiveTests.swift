import CoreGraphics
import Foundation
import Testing
@testable import PhoneAX

// Ported from iphone-control, the tests in crates/ictl-ax/src/archive.rs, and against Apple's own archiver.

/// An archive whose outermost object is the first of `objects`; `$null` comes before them.
private func archive(_ objects: [Plist]) -> [UInt8] {
    Plist.dict([
        ("$archiver", .string("NSKeyedArchiver")), ("$objects", .array([.string("$null")] + objects)), ("$top", .dict([("root", .uid(1))])),
    ]).encoded()
}
private func named(_ name: String) -> Plist { .dict([("$classname", .string(name))]) }
private func real(_ number: Double) -> Plist {
    var bytes: [UInt8] = [0x23]
    bytes.append(bigEndian: number.bitPattern)
    return .scalar(bytes)
}
/// An archive as XML, its outermost value in place.
private func xml(_ root: Any) -> [UInt8] {
    let file: [String: Any] = ["$archiver": "NSKeyedArchiver", "$objects": ["$null"], "$top": ["root": root]]
    return Array(try! PropertyListSerialization.data(fromPropertyList: file, format: .xml, options: 0))
}
private func header(_ bytes: [UInt8]) -> [Obj]? {
    guard var archive = try? Archive(bytes[...]), let head = try? archive.outline(["associatedRequestType", "notification"]),
        head.className == Response.className else { return nil }
    return head.fields
}

struct ArchiveTests {
    @Test func aCircleReadsAsNull() throws {
        // 1: a list of itself and of a string
        let bytes = archive([.dict([("$class", .uid(2)), ("NS.objects", .array([.uid(1), .uid(3)]))]), named("NSArray"), .string("x")])
        #expect(try decode(bytes) == .array([.null, .str("x")]))
        #expect(try decode(archive([.uid(1)])) == .null)
    }

    @Test func anArchiveBuiltToBlowUpIsRefused() throws {
        func archive(_ levels: Int) -> [UInt8] {
            var writer = ArchiveWriter()
            let root = bomb(&writer, levels)
            return writer.finish(root)
        }
        let (error, took) = await_ { try decode(archive(60)) }
        #expect(error == .archive("too many values for its size"))
        #expect(took < .seconds(5))
        // Shared, but small.
        #expect(try decode(archive(4)).asArray?.count == 2)
        // An allowance used up exactly is enough; one less is not.
        var whole = try Archive(archive(4)[...], budget: 1_000_000)
        _ = try whole.decode()
        let took_ = 1_000_000 - whole.budget
        var enough = try Archive(archive(4)[...], budget: took_)
        #expect(throws: Never.self) { try enough.decode() }
        var short = try Archive(archive(4)[...], budget: took_ - 1)
        #expect(throws: AxError.self) { try short.decode() }
    }

    /// On the small stack of a task, which reading it by calls within calls ran out of.
    @Test func aDeepArchiveNeedsNoStack() async throws {
        var writer = ArchiveWriter()
        var inner = writer.add(.string("end"))
        for _ in 0..<5000 { inner = writer.list([inner]) }
        let bytes = writer.finish(inner)
        let depth = try await Task.detached {
            var (value, depth) = (try decode(bytes), 0)
            while case .array(let items) = value, let first = items.first { (value, depth) = (first, depth + 1) }
            #expect(value == .null)
            return depth
        }.value
        #expect(depth == 100) // two levels each: the reference, and the list
    }

    @Test func aPointIsAnNSValue() throws {
        let r = try decode(encodeRequest(6, nil, [("point", .point(Point(x: 44, y: 48.5))), ("displayId", .int(2))], clientType: 2))
        #expect(r.field("requestType") == .int(6))
        #expect(r.field("translation") == .null)
        #expect(r.field("parameters")?.field("point") == .point(Point(x: 44, y: 48.5)))
        #expect(r.field("parameters")?.field("displayId") == .int(2))
    }

    @Test func simpleValuesComeBack() throws {
        #expect(try decode(encodeScalar(.bool(true))) == .bool(true))
        #expect(try decode(encodeScalar(.int(7))) == .int(7))
        #expect(try decode(encodeData(Array("abc".utf8))) == .data(Array("abc".utf8)[...]))
        #expect(try decode(encodeIntDict([("com.apple.private.DTXConnection", 1)])).field("com.apple.private.DTXConnection") == .int(1))
    }

    @Test func aRequestReadsAsWhatItAsks() throws {
        let object = ObjectRef(pid: 39, id: .max - 5, isApp: true)
        let r = try decode(encodeRequest(5, object, [("attributes", .ints([8, 21])), ("pid", .int(39))], clientType: 2))
        #expect(r.className == "AXPTranslatorRequest")
        #expect(r.field("requestType") == .int(5))
        let t = try #require(r.field("translation"))
        #expect(t.className == "AXPTranslationObject")
        #expect(t.field("objectID") == .int(Int128(UInt64.max - 5)))
        #expect(t.field("bridgeDelegateToken") == .null)
        #expect(r.field("parameters")?.field("attributes") == .array([.int(8), .int(21)]))
        #expect(r.field("parameters")?.field("pid") == .int(39))
        let bare = try decode(encodeRequest(4, nil, [], clientType: 2))
        #expect(bare.field("translation") == .null)
        #expect(bare.field("parameters") == .null)
    }

    /// Whatever the numbers are: where the Rust code had a template to fill in, nothing may be shared or grow.
    @Test func aQuestionReadsBackForNumbersOfEverySize() throws {
        let pids = [0, 1, -1, 39, Int(Int32.max), Int(Int32.min), .max, .min, -0x517C_C1B7_2722_0A95]
        let ids: [UInt64] = [0, 1, 2, 5, UInt64(UInt32.max), UInt64(Int64.max) - 1, UInt64(Int64.max), UInt64(Int64.max) + 1, .max - 5, .max]
        for list in [[], [8, 21], Attr.walk, Attr.keyboardKey] {
            var sizes: Set<Int> = []
            for pid in pids {
                for id in ids {
                    for isApp in [false, true] {
                        let object = ObjectRef(pid: pid, id: id, isApp: isApp)
                        let bytes = encodeRequest(5, object, [("attributes", .ints(list))], clientType: 2)
                        let r = try decode(bytes)
                        #expect(r.field("translation").flatMap(objectRef) == object)
                        #expect(r.field("translation")?.field("didPopuldateAppInfo") == .bool(false))
                        #expect(r.field("parameters")?.field("attributes") == .array(list.map { .int(Int128($0)) }))
                        sizes.insert(bytes.count)
                    }
                }
            }
            #expect(sizes.count == 2) // ids up to Int64, and beyond
        }
    }

    @Test func numbersOfRectsAndPoints() {
        #expect(numbers("{{20, 116.66666666666667}, {64.5, 40}}") == [20, 116.66666666666667, 64.5, 40])
        #expect(numbers("{215, -3e2}") == [215, -300])
    }

    @Test func theHeadOfAnAnswerIsReadWithoutTheRest() throws {
        #expect(header(attributes(ObjectRef(pid: 10, id: 1, isApp: true), "hi")) == [.int(5), .int(0)])
        // What it holds may be anything.
        let tree = response(.int(11)) { bomb(&$0) }
        #expect(throws: AxError.self) { try decode(tree) }
        #expect(header(tree) == [.int(11), .int(0)])
        // Missing, null, or elsewhere in the file.
        let odd = archive([.dict([("$class", .uid(2)), ("associatedRequestType", .uid(0)), ("notification", .uid(3))]), named("AXPTranslatorResponse"), .int(42)])
        #expect(header(odd) == [.null, .int(42)])
        #expect(header(archive([.dict([("$class", .uid(2))]), named("AXPTranslatorResponse")])) == [.null, .null])
        // Over 64 KiB and 256 objects; a negative number.
        let big = response(.int(11), notification: -1) { writer in
            let items = (0..<302).map { writer.add(.string("filler-element-\($0)")) }
            return writer.list([writer.add(.data([UInt8](repeating: 0x5a, count: 70_000)))] + items)
        }
        #expect(header(big) == [.int(11), .int(-1)])
        // Keys and numbers of other kinds.
        #expect(header(response(.int(5), more: [("备注", .string("ok"))])) == [.int(5), .int(0)])
        #expect(header(response(real(4)))?.first?.asInt == 4)
        // No answer at all.
        #expect(header(archive([.dict([("$class", .uid(2)), ("associatedRequestType", .int(11))]), named("SomeOtherClass")])) == nil)
        #expect(header(archive([.uid(1)])) == nil)
        for bad in [[], Array("bplist00".utf8), [UInt8](repeating: 0, count: 64), Array(("bplist00" + String(repeating: "x", count: 40)).utf8)] {
            #expect(header(bad) == nil)
            #expect(throws: AxError.self) { try decode(bad) }
        }
    }

    @Test func theNameOfAMethodInEveryShape() throws {
        for name in ["processDataFromRemoteDevice:", "hostAPIVersion", "", "中文选择器"] { #expect(try decode(encodeScalar(.string(name))) == .str(name)) }
        for value in [Plist.string("a:"), .uid(3)] {
            let bytes = archive([.dict([("$class", .uid(2)), ("NS.string", value)]), named("NSMutableString"), .string("a:")])
            #expect(try decode(bytes) == .str("a:"))
        }
        #expect(try decode(xml("xmlSel:")) == .str("xmlSel:"))
        #expect(try decode(xml(Data([1, 2]))) == .data([1, 2]))
        #expect(try decode(archive([.string("$null")])) == .null)
        #expect(try decode(encodeScalar(.int(42))).asStr == nil)
    }

    /// Any one byte wrong, or the end missing: an error or something else, but no crash.
    @Test func damagedOnesDoNoHarm() {
        let good = attributes(ObjectRef(pid: 10, id: .max, isApp: true), "nhãn", type: 9, children: [ObjectRef(pid: 10, id: 2, isApp: false)])
        for place in good.indices {
            _ = try? decode(good[..<place])
            for value in [0x00, 0x0f, 0x7f, 0x80, 0xff, good[place] ^ 0x10] as [UInt8] {
                var bad = good
                bad[place] = value
                _ = try? decode(bad)
            }
        }
    }
}

private func await_(_ work: () throws -> some Any) -> (AxError?, Duration) {
    let started = Instant.now
    do { _ = try work() } catch { return (error as? AxError, started.duration(to: .now)) }
    return (nil, started.duration(to: .now))
}

// MARK: Against Apple's own

/// Stands for one of the phone's classes, whichever name it goes by.
@objc(PhoneAXTestsStand)
private final class Stand: NSObject, NSCoding {
    var fields: [String: Any] = [:]
    static let keys = ["translation", "parameters"]
    static let numbers = ["requestType", "attributeType", "actionType", "clientType"]

    init(_ fields: [String: Any]) { self.fields = fields }
    func encode(with coder: NSCoder) {
        for (key, value) in fields {
            if let number = value as? Int { coder.encode(number, forKey: key) } else { coder.encode(value, forKey: key) }
        }
    }
    init?(coder: NSCoder) {
        for key in Self.numbers where coder.containsValue(forKey: key) { fields[key] = coder.decodeInteger(forKey: key) }
        for key in Self.keys { fields[key] = coder.decodeObject(forKey: key) }
    }
}
/// Another, as two classes in one archive need two.
@objc(PhoneAXTestsInner)
private final class Inner: NSObject, NSCoding {
    let (pid, id, isApp): (Int, NSNumber?, Bool)
    init(_ pid: Int, _ id: UInt64, _ isApp: Bool) { (self.pid, self.id, self.isApp) = (pid, NSNumber(value: id), isApp) }
    func encode(with coder: NSCoder) {
        coder.encode(pid, forKey: "pid")
        coder.encode(id, forKey: "objectID")
        coder.encode(isApp, forKey: "isApplicationElement")
    }
    init?(coder: NSCoder) {
        (pid, id, isApp) = (
            coder.decodeInteger(forKey: "pid"), coder.decodeObject(forKey: "objectID") as? NSNumber, coder.decodeBool(forKey: "isApplicationElement"))
    }
}

struct AppleTests {
    @Test func whatApplesArchiverWritesWeRead() throws {
        let child = Inner(39, .max - 7, false)
        let answer = Stand([
            "associatedRequestType": 5, "notification": 0, "error": 0, "associatedTranslationObject": Inner(39, 12, true),
            "resultData": [
                33: "Cài đặt 😀", 61: 9, 77: NSNumber(value: UInt64(1) << 53), 21: NSValue(rect: NSRect(x: 20, y: 116.5, width: 64.25, height: 40)),
                1: NSValue(point: NSPoint(x: 52.5, y: 136)), 8: [child], 47: NSValue(range: NSRange(location: 3, length: 4)),
            ] as [NSNumber: Any],
        ])
        let archiver = NSKeyedArchiver(requiringSecureCoding: false)
        archiver.setClassName("AXPTranslatorResponse", for: Stand.self)
        archiver.setClassName("AXPTranslationObject", for: Inner.self)
        archiver.encode(answer, forKey: NSKeyedArchiveRootObjectKey)
        archiver.finishEncoding()

        let r = try #require(Response(try decode(archiver.encodedData)))
        #expect(r.type == 5 && r.error == 0 && r.object == ObjectRef(pid: 39, id: 12, isApp: true))
        let (e, children) = element(r.object, r.result, depth: 0)
        #expect(e.label == "Cài đặt 😀" && Node.kind(e) == "Button" && e.traits == TraitBit.switch)
        #expect(e.frame == Frame(x: 20, y: 116.5, w: 64.25, h: 40) && e.activation == Point(x: 52.5, y: 136))
        #expect(e.selectedRange == NSRange(location: 3, length: 4))
        #expect(children == [ObjectRef(pid: 39, id: .max - 7, isApp: false)])
    }

    @Test func whatWeWriteApplesUnarchiverReads() throws {
        func read(_ bytes: [UInt8]) throws -> Any? {
            let reader = try NSKeyedUnarchiver(forReadingFrom: Data(bytes))
            reader.requiresSecureCoding = false
            reader.setClass(Stand.self, forClassName: "AXPTranslatorRequest")
            reader.setClass(Inner.self, forClassName: "AXPTranslationObject")
            return reader.decodeObject(forKey: NSKeyedArchiveRootObjectKey)
        }
        let object = ObjectRef(pid: 39, id: .max - 7, isApp: true)
        let asked = try #require(try read(encodeRequest(5, object, [("attributes", .ints(Attr.walk))], clientType: 2)) as? Stand)
        #expect(asked.fields["requestType"] as? Int == 5 && asked.fields["clientType"] as? Int == 2)
        let about = try #require(asked.fields["translation"] as? Inner)
        #expect(about.pid == 39 && about.id?.uint64Value == .max - 7 && about.isApp)
        #expect((asked.fields["parameters"] as? [String: [Int]]) == ["attributes": Attr.walk])

        let point = try #require(try read(encodeRequest(6, nil, [("point", .point(Point(x: 44, y: 48.5))), ("displayId", .int(2))], clientType: 2)) as? Stand)
        let params = try #require(point.fields["parameters"] as? [String: Any])
        #expect((params["point"] as? NSValue)?.pointValue == NSPoint(x: 44, y: 48.5) && params["displayId"] as? Int == 2)

        #expect(try read(encodeScalar(.bool(false))) as? Bool == false)
        #expect(try read(encodeScalar(.string("phím"))) as? String == "phím")
        #expect(try read(encodeData([1, 2, 3])) as? Data == Data([1, 2, 3]))
        #expect(try read(encodeIntDict([("a", 0), ("b", 1)])) as? [String: Int] == ["a": 0, "b": 1])
    }
}
