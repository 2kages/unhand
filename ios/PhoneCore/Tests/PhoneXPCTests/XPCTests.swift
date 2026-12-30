import Foundation
import PhoneBytes
import Testing
@testable import PhoneXPC
import struct PhoneXPC.XPCDictionary

private let id = UUID(uuidString: "00112233-4455-6677-8899-AABBCCDDEEFF")!

private let objects: [String: XPCObject] = [
    "null": .null, "true": true, "false": false,
    "int64": .int64(-2), "int64 max": .int64(.max), "uint64": .uint64(258), "uint64 max": .uint64(.max),
    "double": .double(-1234.5678), "date": .date(nanoseconds: 1_798_675_200_123_456_789), "uuid": .uuid(id),
    "string 0": "", "string 1": "a", "string 2": "ab", "string 3": "abc", "string 4": "abcd", "string unicode": "Máy ảnh 📷",
    "data 0": .data(Data()), "data 1": .data(Data([1])), "data 3": .data(Data([1, 2, 3])), "data 4": .data(Data([1, 2, 3, 4])), "data 5": .data(Data([1, 2, 3, 4, 5])),
    "empty dictionary": [:], "empty array": [],
    "nested": [
        "z": .int64(1),
        "yy": .uint64(2),
        "xxx": [true, "two", ["three": .double(3)]],
        "wwww": ["id": .uuid(id), "none": .null, "bytes": .data(Data([9, 8, 7]))],
        "a": [],
    ],
    "file transfer": ["image": .fileTransfer(msgId: 3, data: ["s": .uint64(70000)]), "after": true],
]

@Test func objectsAreWrittenAndReadAsTheRustCodeDoes() throws {
    let all = try vectors("xpc", "objects", in: .module)
    #expect(all.count == objects.count)
    for vector in all {
        let name = vector["name"] as! String
        let object = try #require(objects[name], "\(name)")
        #expect(object.encode().hex == vector["bytes"] as? String, "\(name)")
        #expect(try XPCObject.decode(Data(hex: vector["bytes"] as! String)) == object, "\(name)")
        #expect(same(object.plain, vector["plain"]), "\(name): \(object.plain)")
    }
}

@Test func malformedObjectsAreRefused() throws {
    for vector in try vectors("xpc", "malformed", in: .module) {
        do {
            _ = try XPCObject.decode(Data(hex: vector["bytes"] as! String))
            Issue.record("\(vector["name"]!) was read")
        } catch let failure as Failure { #expect(failure.why == vector["error"] as? String) }
    }
    // Cut short anywhere it is an error, not a crash; only the filling at the end may be missing.
    let whole = objects["nested"]!.encode()
    for count in 0..<whole.count { #expect(throws: Failure.self) { try XPCObject.decode(whole.prefix(count)) } }
}

@Test func aDictionaryKeepsItsOrder() {
    var all: XPCDictionary = ["b": .int64(1), "a": .int64(2), "b": .int64(3)]
    #expect(all.keys == ["b", "a"] && all["b"] == .int64(3))
    all["c"] = "x"
    all["b"] = nil
    #expect(all.map(\.0) == ["a", "c"])
}

@Test func numbersOfEitherKindAreRead() {
    #expect(XPCObject.uint64(5).asSignedInteger == 5 && XPCObject.int64(5).asUnsignedInteger == 5)
    #expect(XPCObject.uint64(.max).asSignedInteger == nil && XPCObject.int64(-1).asUnsignedInteger == nil)
}

@Test func messagesAreCutOutOfWhatHasCome() throws {
    let first = XPCMessage(flags: [.data, .alwaysSet, .wantingReply], message: ["a": true], id: 7).encode()
    let second = XPCMessage(flags: .init(rawValue: 0x201), id: 8).encode()
    #expect(first.prefix(8).hex == "920bb02901010100")
    for count in 0..<first.count { #expect(try XPCMessage.decode(first.prefix(count)) == nil) }
    let (message, count) = try #require(try XPCMessage.decode(first + second))
    #expect(message == XPCMessage(flags: .init(rawValue: 0x10101), message: ["a": true], id: 7) && count == first.count)
    #expect(try XPCMessage.decode((first + second).dropFirst(count))?.0 == XPCMessage(flags: .init(rawValue: 0x201), id: 8))
}

@Test func framesComeBackAsTheyWere() throws {
    let all: [Frame] = [
        .settings([.maxConcurrentStreams(100), .initialWindowSize(1_048_576)], streamId: 0, flags: 0), .settings([], streamId: 0, flags: 1),
        .windowUpdate(983_041, streamId: 3), .headers(streamId: 1), .rstStream(streamId: 5),
        .data(Data(), streamId: 5, endStream: true), .data(.pattern(16384), streamId: 7, endStream: false),
    ]
    for frame in all {
        let bytes = frame.serialize()
        let (read, count) = try #require(try Frame.parse(bytes + [1, 2]))
        #expect(read == frame && count == bytes.count)
        #expect(try Frame.parse(bytes.dropLast()) == nil)
    }
}

@Test func whoWeAreIsMadeOfTheName() throws {
    for vector in try vectors("xpc", "uuids", in: .module) {
        #expect(RemoteXpcClient.uuid3(dns: vector["name"] as! String).uuidString.lowercased() == vector["uuid"] as? String)
    }
    #expect(RemoteXpcClient.defaultHandshakeUuid == RemoteXpcClient.defaultHandshakeUuid)
}

private func opened(_ stream: ByteStream) async throws -> RemoteXpcClient {
    let client = try await RemoteXpcClient(stream)
    try await client.doHandshake()
    return client
}

@Test func exchangesAreThoseOfTheRustCode() async throws {
    for vector in try vectors("xpc", "exchanges", in: .module) {
        try await replay(vector) { stream in
            let client = try await opened(stream)
            switch vector["name"] as? String {
            case "opening": return nil
            case "who we are":
                try await client.sendDeviceHandshake(uuid: id)
                return nil
            case "question and answers":
                try await client.sendObject(["ask": "something"], expectReply: true)
                var got = [try await client.recv().plain, try await client.recvRoot().plain]
                try await client.sendObject(["tell": "something"], expectReply: false)
                got.append(try await client.recv().plain)
                got.append(try await client.recv().plain)
                return got
            case "files":
                try await client.sendObject(["file": .fileTransfer(msgId: 1, data: ["s": .uint64(90_000)])], expectReply: true)
                // A part of something larger, as the image is.
                try await client.sendFileTransfer(1, (Data([1, 2, 3]) + Data.pattern(90_000)).dropFirst(3))
                try await client.sendFileTransfer(2, Data())
                try await client.sendFileTransfer(3, .pattern(180_000))
                return try await client.recv().plain
            default: return try await client.recv().plain
            }
        }
    }
}

@Test func theListOfServicesIsReadAsTheRustCodeDoes() async throws {
    for vector in try vectors("xpc", "handshakes", in: .module) {
        try await replay(vector) { stream in
            let rsd = try await RsdHandshake(stream: stream, uuid: id)
            let services = rsd.services.mapValues { s in
                ["entitlement": s.entitlement, "port": s.port, "usesRemoteXpc": s.usesRemoteXpc, "features": s.features ?? NSNull(), "serviceVersion": s.serviceVersion ?? NSNull()] as [String: Any]
            }
            return ["services": services, "protocolVersion": rsd.protocolVersion, "uuid": rsd.uuid, "properties": rsd.properties.mapValues(\.plain)] as [String: Any]
        }
    }
}

// MARK: - Whole exchanges with a phone in this process

private struct Echo: RsdService {
    static let rsdServiceName = "echo"
    let xpc: RemoteXpcClient
    init(stream: ByteStream) async throws { xpc = try await opened(stream) }
}

@Test func filesLargerThanTheRoomForThemArrive() async throws {
    let phone = Phone([1: { try await Peer { asked, files in ["got": .array([1, 2].map { .data(files[$0]!) }), "asked": asked["name"]!] }.serve($0) }])
    let client = try await opened(phone.connect(port: 1))
    let (large, small) = (Data.pattern(1_500_000), Data.pattern(3))
    let got = try await within("files", 20) {
        try await client.sendObject(["name": "x", "a": .fileTransfer(msgId: 1, data: [:]), "b": .fileTransfer(msgId: 2, data: [:])], expectReply: true)
        try await client.sendFileTransfer(1, large)
        try await client.sendFileTransfer(2, small)
        return try await client.recv()
    }
    #expect(got == ["got": [.data(large), .data(small)], "asked": "x"])
}

@Test func anAnswerIsNotLostToOneWhoGaveUp() async throws {
    let (ours, its) = Pipe.pair()
    let client = try await opened(ours)
    let answer = Peer.message(["late": true], on: 3)
    try await its.write(answer.prefix(40))
    await #expect(throws: Failure.self) { try await within("answer", 0.05) { try await client.recv() } }
    try await its.write(answer.dropFirst(40))
    #expect(try await within("answer", 5) { try await client.recv() } == ["late": true])
}

@Test func servicesAreReachedThroughTheList() async throws {
    let phone = Phone([1: Phone.list(["echo": 2, "gone": 3]), 2: { try await Peer { asked, _ in ["echo": asked] }.serve($0) }])
    let services = RsdServices(try await RsdHandshake(stream: phone.connect(port: 1)), through: phone)
    #expect(services.rsd.services.mapValues(\.port) == ["echo": 2, "gone": 3])
    let echo: Echo = try await services.connect()
    for word: XPCObject in ["a", "b"] {
        try await echo.xpc.sendObject(["word": word], expectReply: true)
        #expect(try await echo.xpc.recv() == ["echo": ["word": word]])
    }
    await #expect(throws: Failure.self) { try await services.open("none") }
    await #expect(throws: Failure.self) { try await services.open("gone") }
}

/// Neither the room on the stream nor that on the connection is overrun when only the other one was made larger.
@Test(arguments: [0, 5] as [UInt32]) func noMoreIsSentThanEachWindowAllows(larger: UInt32) async throws {
    let stream = Script(Frame.windowUpdate(1_000_000, streamId: larger).serialize())
    let client = try await RemoteXpcClient(stream)
    await #expect(throws: Failure.self) { try await client.sendFileTransfer(1, .pattern(100_000)) }
    var (rest, sent) = (stream.written.dropFirst(24), 0)
    while let (frame, count) = try Frame.parse(rest) {
        if case .data(let part, _, _) = frame { sent += part.count }
        rest = rest.dropFirst(count)
    }
    #expect(sent == 24 + 3 * 16384) // a fourth part would be more than 65535
}
