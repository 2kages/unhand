import Foundation
import PhoneBytes
import Testing
@testable import PhoneXPC

/// The phone's end of an XPC connection, as small as the tests need it. It is strict about how much may be sent, and gives new
/// room only when nearly all is used up.
struct Peer: Sendable {
    /// What to say to a request, given the files that came with it. Nil: nothing.
    let answer: @Sendable (XPCObject, [UInt64: Data]) async throws -> XPCObject?

    static func message(_ object: XPCObject?, on channel: UInt32, flags: UInt32 = 0x20101) -> Data {
        Frame.data(XPCMessage(flags: .init(rawValue: flags), message: object, id: 1).encode(), streamId: channel, endStream: false).serialize()
    }

    func serve(_ stream: ByteStream) async throws {
        #expect(try await stream.read(exactly: 24) == Data("PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n".utf8))
        try await stream.write(Frame.settings([.maxConcurrentStreams(100), .initialWindowSize(50_000)], streamId: 0, flags: 0).serialize())
        try await stream.write(Self.message([:], on: 1, flags: 1) + Self.message(nil, on: 3, flags: 0x400001))
        var received = Data(), all = 65535, room: [UInt32: Int] = [:], came: [UInt32: Data] = [:]
        var files: [UInt64: Data] = [:], names: [UInt32: UInt64] = [:], asked: XPCObject?, acknowledged = false
        while true {
            guard let (frame, count) = try Frame.parse(received) else {
                let more = try await stream.read(upTo: 100_000)
                if more.isEmpty { return }
                received += more
                continue
            }
            received = Data(received.dropFirst(count))
            if case .settings(_, _, 1) = frame { acknowledged = true }
            guard case .data(let part, let id, let end) = frame else { continue }
            // Before our setting is acknowledged, the client may still count with the usual size.
            let left = room[id, default: 65535] - part.count
            all -= part.count
            guard all >= 0, left >= (acknowledged ? 0 : -15535) else { throw Failure("more was sent than there is room for") }
            room[id] = left
            if all < 16384 { try await stream.write(Frame.windowUpdate(40_000, streamId: 0).serialize()); all += 40_000 }
            if left < 16384 + 15535 { try await stream.write(Frame.windowUpdate(40_000, streamId: id).serialize()); room[id]! += 40_000 }
            came[id, default: Data()] += part
            if id > 3 {
                if names[id] == nil, let (preamble, count) = try XPCMessage.decode(came[id]!) {
                    #expect(preamble.message == nil && preamble.flags == [.alwaysSet, .fileTxStreamRequest])
                    names[id] = preamble.id
                    came[id] = Data(came[id]!.dropFirst(count))
                }
                if end {
                    files[names[id]!] = came[id]
                    came[id] = nil
                    try await stream.write(Frame.rstStream(streamId: id).serialize())
                }
            } else {
                while let (message, count) = try XPCMessage.decode(came[id]!) {
                    came[id] = Data(came[id]!.dropFirst(count))
                    if message.flags.contains(.data) { asked = message.message }
                }
            }
            guard let request = asked, files.count == request.asDictionary?.filter({ if case .fileTransfer = $0.1 { true } else { false } }).count else { continue }
            asked = nil
            if let object = try await answer(request, files) { try await stream.write(Self.message(object, on: 3)) }
        }
    }
}

/// A phone with services on ports. The first port has the list of them.
final class Phone: Dialer, @unchecked Sendable {
    private let lock = NSLock()
    private let serve: [UInt16: @Sendable (ByteStream) async throws -> Void]
    private var opened: [ByteStream] = []

    init(_ serve: [UInt16: @Sendable (ByteStream) async throws -> Void]) { self.serve = serve }

    func connect(port: UInt16) async throws -> ByteStream {
        guard let serve = serve[port] else { throw Failure("refused") }
        let (ours, its) = Pipe.pair()
        lock.withLock { opened.append(its) }
        Task {
            do { try await serve(its) } catch { Issue.record(error) }
            its.close()
        }
        return ours
    }

    /// `names`: the port of each service.
    static func list(_ names: [String: UInt16]) -> @Sendable (ByteStream) async throws -> Void {
        var services: XPCObject = [:]
        if case .dictionary(var all) = services {
            for (name, port) in names { all[name] = ["Entitlement": "e", "Port": .string("\(port)"), "Properties": ["UsesRemoteXPC": true]] }
            services = .dictionary(all)
        }
        let told: XPCObject = ["MessagingProtocolVersion": .uint64(7), "UUID": .uuid(UUID()), "Properties": [:], "Services": services]
        return { stream in
            try await Peer { asked, _ in
                #expect(asked["MessageType"] == "Handshake")
                try await stream.write(Peer.message(told, on: 1))
                return nil
            }.serve(stream)
        }
    }
}
