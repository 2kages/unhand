// Ported from idevice 0.1.69, src/xpc/http2/mod.rs and src/xpc/http2/frame.rs, Copyright (c) 2026 Jackson Coxson, MIT
// (ios/licenses/idevice-MIT.txt).
import Foundation
import PhoneBytes

/// The few kinds of HTTP/2 frames that Apple's services use. Any other one is an error.
enum Frame: Equatable {
    enum Setting: Equatable {
        case maxConcurrentStreams(UInt32)
        case initialWindowSize(UInt32)
    }

    case data(Data, streamId: UInt32, endStream: Bool)
    /// What it says is of no interest; it opens a stream.
    case headers(streamId: UInt32)
    case rstStream(streamId: UInt32)
    case settings([Setting], streamId: UInt32, flags: UInt8)
    case windowUpdate(UInt32, streamId: UInt32)

    static let headerCount = 9

    func serialize() -> Data {
        switch self {
        case .data(let payload, let stream, let end): return Self.frame(0, end ? 1 : 0, stream, payload)
        case .headers(let stream): return Self.frame(1, 4, stream, Data())
        case .rstStream(let stream): return Self.frame(3, 0, stream, Data(count: 4))
        case .settings(let all, let stream, let flags):
            var body = Data()
            for setting in all {
                switch setting {
                case .maxConcurrentStreams(let n): body += [0, 3] + Self.big(n)
                case .initialWindowSize(let n): body += [0, 4] + Self.big(n)
                }
            }
            return Self.frame(4, flags, stream, body)
        case .windowUpdate(let more, let stream): return Self.frame(8, 0, stream, Data(Self.big(more)))
        }
    }

    private static func big(_ n: UInt32) -> [UInt8] { withUnsafeBytes(of: n.bigEndian, Array.init) }

    private static func frame(_ kind: UInt8, _ flags: UInt8, _ stream: UInt32, _ body: Data) -> Data {
        var out = Data(capacity: headerCount + body.count)
        out.append(contentsOf: big(UInt32(body.count)).dropFirst())
        out.append(contentsOf: [kind, flags])
        out.append(contentsOf: big(stream))
        out.append(body)
        return out
    }

    /// The frame at the start of `bytes` and how many it takes up. Nil: not all of it is there yet.
    static func parse(_ bytes: Data) throws -> (Frame, count: Int)? {
        func number(_ part: Data) -> UInt32 { part.reduce(0) { $0 << 8 | UInt32($1) } }
        guard bytes.count >= headerCount else { return nil }
        let head = [UInt8](bytes.prefix(headerCount))
        let count = headerCount + Int(number(bytes.prefix(3)))
        guard bytes.count >= count else { return nil }
        let (kind, flags, stream) = (head[3], head[4], number(Data(head[5...])))
        let body = Data(bytes.dropFirst(headerCount).prefix(count - headerCount))
        switch kind {
        case 0: return (.data(body, streamId: stream, endStream: flags & 1 != 0), count)
        case 1: return (.headers(streamId: stream), count)
        case 3: return (.rstStream(streamId: stream), count)
        case 4:
            let settings = try stride(from: 0, through: body.count - 6, by: 6).map { at -> Setting in
                let value = number(body[at + 2..<at + 6])
                switch number(body[at..<at + 2]) {
                case 3: return .maxConcurrentStreams(value)
                case 4: return .initialWindowSize(value)
                case let other: throw Failure("unknown http setting type: \(other)")
                }
            }
            return (.settings(settings, streamId: stream, flags: flags), count)
        case 7: throw Failure("go away packet received: \(body.count < 8 ? "<MISSING>" : String(decoding: body[8...], as: UTF8.self))")
        case 8:
            guard body.count == 4 else { throw Failure("HTTP/2 window update frame body was not 4 bytes") }
            return (.windowUpdate(number(body), streamId: stream), count)
        default: throw Failure("unknown http frame type: \(kind)")
        }
    }
}

/// As much of HTTP/2 as Apple's services need. It reads only while somebody waits: for a payload, or for room to send.
actor Http2Client {
    private static let magic = Data("PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n".utf8)
    private static let maxFrame = 16384
    /// What each side may send before the other gives it more room, unless said otherwise.
    private static let defaultWindow = 65535

    private let stream: ByteStream
    private var cache: [UInt32: [Data]] = [:]
    /// How much we may still send, in all and per stream.
    private var connectionWindow = defaultWindow
    private var streamWindows: [UInt32: Int] = [:]
    /// What a new stream starts with.
    private var initialWindow = defaultWindow
    /// Not yet a whole frame. Kept here, so that a read that was given up loses nothing.
    private var received = Data()
    /// The phone resets these once it has the whole file, which is no error.
    private var finishedTransfers: Set<UInt32> = []

    init(_ stream: ByteStream) async throws {
        self.stream = stream
        try await stream.write(Self.magic)
    }

    deinit { stream.close() }

    nonisolated func close() { stream.close() }

    func setSettings(_ settings: [Frame.Setting], streamId: UInt32) async throws {
        try await stream.write(Frame.settings(settings, streamId: streamId, flags: 0).serialize())
    }

    func windowUpdate(_ increment: UInt32, streamId: UInt32) async throws {
        try await stream.write(Frame.windowUpdate(increment, streamId: streamId).serialize())
    }

    func openStream(_ id: UInt32) async throws {
        try await stream.write(Frame.headers(streamId: id).serialize())
    }

    /// Waits for room where the phone's windows are full: it ends the connection of one who sends more. `payload` is cut into
    /// frames one after the other, never copied as a whole. `endStream`: nothing more comes on this stream.
    func send(_ payload: Data, streamId: UInt32, endStream: Bool = false) async throws {
        if endStream { finishedTransfers.insert(streamId) }
        var rest = payload
        repeat {
            let part = rest.prefix(Self.maxFrame)
            rest = rest.dropFirst(part.count)
            while !part.isEmpty, connectionWindow < part.count || streamWindows[streamId, default: initialWindow] < part.count {
                try await pump()
            }
            try await stream.write(Frame.data(part, streamId: streamId, endStream: endStream && rest.isEmpty).serialize())
            connectionWindow -= part.count
            streamWindows[streamId, default: initialWindow] -= part.count
        } while !rest.isEmpty
    }

    /// The next payload on a stream.
    func read(_ streamId: UInt32) async throws -> Data {
        while true {
            if let first = cache[streamId]?.first {
                cache[streamId]?.removeFirst()
                return first
            }
            try await pump()
        }
    }

    private func nextFrame() async throws -> Frame {
        while true {
            if let (frame, count) = try Frame.parse(received) {
                received = Data(received.dropFirst(count))
                return frame
            }
            let more = try await stream.read(upTo: Self.maxFrame)
            guard !more.isEmpty else { throw Failure("HTTP/2 connection closed by peer") }
            received.append(more)
        }
    }

    /// Takes one frame from the phone and does what it asks for.
    private func pump() async throws {
        switch try await nextFrame() {
        case .settings(let settings, let id, let flags) where flags != 1:
            for case .initialWindowSize(let new) in settings {
                // It also holds for the streams there are.
                let change = Int(new) - initialWindow
                initialWindow = Int(new)
                for id in streamWindows.keys { streamWindows[id]! += change }
            }
            try await stream.write(Frame.settings([], streamId: id, flags: 1).serialize())
        case .windowUpdate(let more, 0): connectionWindow += Int(more)
        case .windowUpdate(let more, let id): streamWindows[id, default: initialWindow] += Int(more)
        case .rstStream(let id):
            guard finishedTransfers.remove(id) != nil else { throw Failure("stream reset") }
        case .data(let payload, let id, _):
            // Kept before anything is waited for, so that a read that is given up loses nothing.
            cache[id, default: []].append(payload)
            if !payload.isEmpty {
                let count = UInt32(payload.count)
                try await stream.write(Frame.windowUpdate(count, streamId: 0).serialize() + Frame.windowUpdate(count, streamId: id).serialize())
            }
        case .settings, .headers: break
        }
    }
}
