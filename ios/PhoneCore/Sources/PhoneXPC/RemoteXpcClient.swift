// Ported from idevice 0.1.69, src/xpc/mod.rs, Copyright (c) 2026 Jackson Coxson, MIT (ios/licenses/idevice-MIT.txt).
import CryptoKit
import Foundation
import PhoneBytes

/// Apple's XPC with a service of the phone, over HTTP/2. One conversation at a time. The connection ends with `close()`, or when
/// nobody holds this any more.
public actor RemoteXpcClient {
    private static let root: UInt32 = 1
    private static let reply: UInt32 = 3

    private let http: Http2Client
    private let messageId: UInt64 = 1
    /// What came on a channel and is not yet a whole message. Kept here, so that a read that was given up loses nothing.
    private var partial: [UInt32: Data] = [:]
    /// Ours are odd; the first two are the channels above.
    private var nextFileStream: UInt32 = 5

    public init(_ stream: ByteStream) async throws {
        http = try await Http2Client(stream)
    }

    public nonisolated func close() { http.close() }

    public func doHandshake() async throws {
        try await http.setSettings([.maxConcurrentStreams(100), .initialWindowSize(1_048_576)], streamId: 0)
        try await http.windowUpdate(983_041, streamId: 0)
        try await http.openStream(Self.root)
        try await send(XPCMessage(message: [:], id: messageId), on: Self.root)
        try await http.openStream(Self.reply)
        try await send(XPCMessage(flags: [.initHandshake, .alwaysSet], id: messageId), on: Self.reply)
        // What the bit 0x200 says is not known. The Rust client sends it too.
        try await send(XPCMessage(flags: .init(rawValue: 0x201), id: messageId), on: Self.root)
    }

    /// Tells the phone's list of services who we are. Only for that connection. See `defaultHandshakeUuid`.
    func sendDeviceHandshake(uuid: UUID) async throws {
        try await sendObject([
            "MessageType": "Handshake",
            "MessagingProtocolVersion": .uint64(7),
            "UUID": .uuid(uuid),
            "Properties": ["RemoteXPCVersionFlags": .uint64(0x0100_0000_0000_0006), "SensitivePropertiesVisible": true],
            "Services": [:],
        ], expectReply: false)
    }

    public func sendObject(_ object: XPCObject, expectReply: Bool) async throws {
        try await send(XPCMessage(flags: expectReply ? [.data, .alwaysSet, .wantingReply] : [.data, .alwaysSet], message: object, id: messageId), on: Self.root)
    }

    /// The next answer. Empty messages, which only keep the connection open, are passed over.
    public func recv() async throws -> XPCObject { try await recv(from: Self.reply) }

    /// The next message that the phone sends without being asked.
    public func recvRoot() async throws -> XPCObject { try await recv(from: Self.root) }

    /// Brings the bytes of a file that a `.fileTransfer` in an earlier request has announced under this number.
    public func sendFileTransfer(_ transferId: UInt64, _ data: Data) async throws {
        let id = nextFileStream
        nextFileStream += 2
        try await http.openStream(id)
        try await send(XPCMessage(flags: [.fileTxStreamRequest, .alwaysSet], id: transferId), on: id)
        try await http.send(data, streamId: id)
        try await http.send(Data(), streamId: id, endStream: true)
    }

    private func send(_ message: XPCMessage, on channel: UInt32) async throws {
        try await http.send(message.encode(), streamId: channel)
    }

    private func recv(from channel: UInt32) async throws -> XPCObject {
        while true {
            guard let (message, count) = try XPCMessage.decode(partial[channel] ?? Data()) else {
                let more = try await http.read(channel)
                partial[channel, default: Data()].append(more)
                continue
            }
            partial[channel] = partial[channel].map { Data($0.dropFirst(count)) }
            if let object = message.message, object != [:] { return object }
        }
    }

    /// Who we say we are to the phone. Since iOS 27.2 it takes everybody on one tunnel for one computer, and closes all services
    /// when somebody comes with another UUID. So it must be the same for every connection, and after a restart. This one is made
    /// of the device's name, as pymobiledevice3 does it.
    static let defaultHandshakeUuid: UUID = {
        var name = [CChar](repeating: 0, count: 256)
        guard gethostname(&name, name.count - 1) == 0, name[0] != 0 else { return UUID() }
        return uuid3(dns: String(cString: name))
    }()

    /// A UUID made of a name (RFC 9562, version 3, in the space of DNS names).
    static func uuid3(dns name: String) -> UUID {
        let space: [UInt8] = [0x6b, 0xa7, 0xb8, 0x10, 0x9d, 0xad, 0x11, 0xd1, 0x80, 0xb4, 0x00, 0xc0, 0x4f, 0xd4, 0x30, 0xc8]
        var hash = Array(Insecure.MD5.hash(data: space + Array(name.utf8)))
        hash[6] = hash[6] & 0x0f | 0x30
        hash[8] = hash[8] & 0x3f | 0x80
        return hash.withUnsafeBytes { UUID(uuid: $0.loadUnaligned(as: uuid_t.self)) }
    }
}
