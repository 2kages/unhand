import Foundation
import PhoneBytes
import Testing
@testable import PhoneAX

/// Against the Rust code, byte for byte.
struct VectorTests {
    @Test func theMessagesOfTheHandshakeAndTheEnd() {
        let able = encodeIntDict([("com.apple.private.DTXBlockCompression", 0), ("com.apple.private.DTXConnection", 1)])
        let asked = { DtxFrame(identifier: 7, conversation: $1, channel: $0, expectsReply: true, type: 2) }
        let ours: [String: [UInt8]] = [
            "able": invocation(1, "_notifyOfPublishedCapabilities:", [able]),
            "version": invocation(2, "deviceAPIVersion", expectsReply: true),
            "need": invocation(3, "clientNeedsAccessibility:", [encodeScalar(.bool(true))]),
            "stop": invocation(4, "clientNeedsAccessibility:", [encodeScalar(.bool(false))]),
            "two": invocation(9, "phím:", [encodeData([UInt8](repeating: 7, count: 5000)), encodeScalar(.string("ü"))], expectsReply: true),
            "ack": reply(asked(2, 0)),
            "answer": reply(asked(-1, .max), .int(7)),
        ]
        let theirs = Vectors.all["messages"] as! [String: String]
        #expect(theirs.count == ours.count)
        for (name, message) in ours { #expect(hex(message) == theirs[name], "\(name)") }
    }

    @Test func everyRequest() {
        let all = Vectors.list("requests")
        #expect(all.count > 300)
        for one in all {
            let object = (one["object"] as? [String: Any]).map {
                ObjectRef(pid: $0["pid"] as! Int, id: UInt64($0["id"] as! String)!, isApp: $0["app"] as! Bool)
            }
            let params = (one["params"] as! [[Any]]).map { pair -> (String, Param) in
                let value = pair[1] as! [String: Any]
                let point = value["point"] as? [Double]
                return (pair[0] as! String, point.map { .point(Point(x: $0[0], y: $0[1])) }
                    ?? (value["ints"] as? [Int]).map { .ints($0) } ?? .int(value["int"] as! Int))
            }
            let body = encodeData(encodeRequest(one["type"] as! Int, object, params, clientType: 2))
            #expect(hex(invocation(one["id"] as! UInt32, "processDataFromHost:", [body])) == one["hex"] as? String, "\(named(object)) \(params.first?.0 ?? "")")
        }
    }

    @Test func whatIsInAnArchive() {
        let all = Vectors.list("archives")
        #expect(all.count == 21)
        for (i, one) in all.enumerated() {
            #expect((try? decode(bytes(one["hex"])))?.told == one["told"] as? String, "archive \(i)")
        }
    }

    @Test func theArgumentsOfAMessage() {
        let all = Vectors.list("arguments")
        #expect(all.count == 20)
        for one in all {
            #expect((DtxReader.arguments(bytes(one["hex"])[...]) ?? []).map { hex($0) } == one["arrays"] as? [String], "\(one["hex"]!)")
        }
    }

    @Test func elementsFromOddAttributes() {
        let all = Vectors.list("elements")
        #expect(all.count > 200)
        for one in all {
            let given = (one["given"] as! [[Any]]).map { Obj.Entry(key: .int(Int128($0[0] as! Int)), value: Obj(short: $0[1])) }
            #expect(element(nil, .dict(given), depth: 0).0.line == one["line"] as? String)
        }
    }

    /// The session the Rust code had with a made-up phone, once more with ours: the phone's end says what it said then, and checks
    /// that it is told the same. Several times, as the answers come in at another pace each time.
    @Test func aWholeSessionAgain() async throws {
        let recorded = Vectors.all["session"] as! [String: Any]
        let log = (recorded["log"] as! [[String: String]]).map { ($0["ours"] != nil, Data(bytes($0["ours"] ?? $0["phones"]))) }
        let results = recorded["results"] as! [String: Any]
        for _ in 0..<5 {
            let (ours, theirs) = Pipe.pair()
            let phone = Task { () -> Int in
                for (place, (isOurs, message)) in log.enumerated() {
                    if isOurs {
                        let got = try await theirs.read(exactly: message.count)
                        guard got == message else {
                            Issue.record("message \(place): \(hex(got)) instead of \(hex(message))")
                            theirs.close()
                            return place
                        }
                    } else {
                        try await theirs.write(message)
                    }
                }
                #expect(try await theirs.read(upTo: 1).isEmpty) // nothing more, and closed
                return log.count
            }
            func check(_ walk: (elements: [Element], cutoff: WalkCutoff?), _ name: String) {
                let wanted = results[name] as! [String: Any]
                #expect(walk.elements.map(\.line) == wanted["elements"] as? [String], "\(name)")
                #expect(Node.place(walk.elements, keyboard: [700], web: [900]).map { told($0) } == wanted["places"] as? [String], "\(name)")
                #expect(walk.cutoff.map { "\($0)".lowercased() } == (wanted["cut"] as? String)?.lowercased(), "\(name)")
            }
            let session = try await Session.connect(ours, .seconds(4))
            let time = Duration.seconds(5)
            let front = try await session.frontmostAppWithin(time)
            #expect(named(front) == results["front"] as? String)
            check(try await session.walkReport(front, limit: 400, budget: time), "app")
            check(try await session.walkReport(front, limit: 5, budget: time), "few")
            let board = try await session.appObjectWithin(39, time)
            #expect(named(board) == results["board"] as? String)
            check(try await session.walkReport(board, limit: 80, budget: time, prune: TraitBit.statusBar), "over")
            let wanted = [Attr.frame, Attr.label, Attr.placeholder, Attr.activationPoint, Attr.traits, Attr.automationType]
            let one = try await session.elementAttrsWithin(ObjectRef(pid: 512, id: 3, isApp: false), wanted, time)
            #expect(one?.line == results["one"] as? String)
            #expect(named(try await session.elementAtWithin(Point(x: 215, y: 442.5), display: 1, time)) == results["hit"] as? String)
            #expect(named(try await session.elementAtWithin(Point(x: 0.1, y: 1e-5), display: nil, time)) == results["miss"] as? String)
            let keys = try await session.keyboardKeysWithin(front, time)
            #expect(keys.space?.label == results["space"] as? String)
            #expect(keys.submit?.label == results["submit"] as? String)
            await session.close()
            #expect(try await phone.value == log.count)
        }
    }
}
