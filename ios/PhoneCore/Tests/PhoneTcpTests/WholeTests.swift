import Foundation
import PhoneBytes
import Testing
@testable import PhoneTcp

/// Joins calls: a stack like ours can only call, not be called. Two of them that call the same port are each told that the
/// other has answered; from then on they talk to each other, whole connections at a time. On the way, packets can be lost
/// or change places.
private final class Joint: @unchecked Sendable {
    private struct Side {
        var port: UInt16
        var isn: UInt32
    }

    private let lock = NSLock()
    private let ends: [ByteStream]
    private let addresses: [Data]
    private let toWrite: [AsyncStream<Data>], write: [AsyncStream<Data>.Continuation]
    private var calls: [UInt16: [Side?]] = [:]
    /// Of 1000 packets that carry data or an acknowledgment, how many are lost, and how many come after the next one.
    private let lost: Int, swapped: Int
    private var held: [Data?] = [nil, nil]
    private var state: UInt64 = 42
    private(set) var count = [0, 0], missing = [0, 0]

    /// `ends`: the far ends of the two tunnels; `addresses`: whose stack is behind each.
    init(_ ends: [ByteStream], _ addresses: [Data], lost: Int = 0, swapped: Int = 0) {
        (self.ends, self.addresses, self.lost, self.swapped) = (ends, addresses, lost, swapped)
        let ways = [AsyncStream<Data>.makeStream(), AsyncStream<Data>.makeStream()]
        (toWrite, write) = (ways.map(\.stream), ways.map(\.continuation))
        for side in 0...1 {
            Task.detached {
                for await packet in self.toWrite[side] { try? await ends[side].write(packet) }
            }
            Task.detached {
                defer { self.close() }
                var rest = Data()
                while let more = try? await ends[side].read(upTo: 1 << 20), !more.isEmpty {
                    rest = rest + more
                    var used = 0
                    while let (packet, length) = try! parsed(rest.dropFirst(used)) {
                        self.pass(packet.payload, from: side)
                        used += length
                    }
                    rest = Data(rest.dropFirst(used))
                }
            }
        }
    }

    func close() {
        for one in write { one.finish() }
        for end in ends { end.close() }
    }

    private func chance(_ of1000: Int) -> Bool {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Int(state >> 33) % 1000 < of1000
    }

    private func send(_ segment: TcpPacket, to side: Int) {
        write[side].yield(Ipv6Packet.create(source: addresses[1 - side], destination: addresses[side], payload: segment.create(source: addresses[1 - side], destination: addresses[side])))
    }

    private func pass(_ body: Data, from side: Int) {
        lock.withLock {
            #expect(TcpPacket.checksum(body, source: addresses[side], destination: addresses[1 - side]) == 0)
            var segment = try! TcpPacket.parse(body)
            count[side] += 1
            if segment.flags == .syn {
                var both = calls[segment.destinationPort] ?? [nil, nil]
                let isNew = both[side] == nil
                both[side] = Side(port: segment.sourcePort, isn: segment.sequenceNumber)
                calls[segment.destinationPort] = both
                guard both[0] != nil, both[1] != nil else { return }
                for to in isNew ? [0, 1] : [side] {
                    send(TcpPacket(sourcePort: segment.destinationPort, destinationPort: both[to]!.port, sequenceNumber: both[1 - to]!.isn,
                                   acknowledgmentNumber: both[to]!.isn &+ 1, flags: [.syn, .ack], windowSize: 65534, options: segment.options), to: to)
                }
                return
            }
            guard let to = calls[segment.destinationPort]?[1 - side] else { return }
            if chance(lost) { return missing[side] += 1 }
            (segment.sourcePort, segment.destinationPort) = (segment.destinationPort, to.port)
            let packet = Ipv6Packet.create(source: addresses[side], destination: addresses[1 - side], payload: segment.create(source: addresses[side], destination: addresses[1 - side]))
            if held[side] == nil, chance(swapped) { return held[side] = packet }
            write[1 - side].yield(packet)
            if let late = held[side] { write[1 - side].yield(late); held[side] = nil }
        }
    }
}

private func number(_ count: Int) -> Data { Swift.withUnsafeBytes(of: UInt64(count).bigEndian) { Data($0) } }

/// Same as in `ios/core/examples/vectors_tcp.rs`.
private func serve(_ stream: ByteStream) async throws {
    let what = try await stream.read(exactly: 1)[0]
    let count = try await stream.read(exactly: 8).reduce(0) { $0 << 8 | Int($1) }
    var done = 0
    while done < count {
        if what == UInt8(ascii: "s") {
            let part = pattern(done, min(32768, count - done))
            try await stream.write(part)
            done += part.count
            continue
        }
        let part = try await stream.read(upTo: 32768)
        guard !part.isEmpty else { throw Failure("ended at \(done)") }
        if what == UInt8(ascii: "r") { #expect(part == pattern(done, part.count)) } else { try await stream.write(part) }
        done += part.count
    }
    if what == UInt8(ascii: "r") { try await stream.write(Data("k".utf8)) }
    _ = try? await stream.read(upTo: 1)
}

/// `count` bytes of the pattern come in on `stream`.
private func check(_ stream: ByteStream, _ count: Int) async throws {
    var done = 0
    while done < count {
        let part = try await stream.read(upTo: 65536)
        guard !part.isEmpty else { throw Failure("ended at \(done)") }
        guard part == pattern(done, part.count) else { throw Failure("other bytes at \(done)") }
        done += part.count
    }
    #expect(done == count)
}

/// Six connections at once: both ways together, one way each, and little ones that must not wait for them.
private let connections = 6
private func exchange(_ handle: AdapterHandle, scale: Int) async throws {
    let big = scale << 20
    let plan: [(String, Int)] = [("e", big), ("s", big * 2), ("r", big * 2), ("e", 1), ("s", 12345), ("r", 70001)]
    try await withThrowingTaskGroup(of: Void.self) { group in
        for (n, (what, count)) in plan.enumerated() {
            group.addTask {
                let stream = try await handle.connect(port: 1000 + UInt16(n))
                try await stream.write(Data(what.utf8) + number(count))
                async let sending: Void = { if what != "s" {
                    var done = 0
                    while done < count {
                        let part = pattern(done, min(50001, count - done))
                        try await stream.write(part)
                        done += part.count
                    }
                } }()
                if what == "r" { #expect(try await stream.read(exactly: 1) == Data("k".utf8)) } else { try await check(stream, count) }
                try await sending
                stream.close()
            }
        }
        try await group.waitForAll()
    }
}

@Suite struct Whole {
    @Test(arguments: [(0, 0, 1220, 4), (0, 0, 15940, 8), (2, 0, 1220, 1), (0, 5, 1220, 1), (3, 5, 1220, 1)])
    func swiftWithSwift(lost: Int, swapped: Int, mss: Int, scale: Int) async throws {
        let (a, aFar) = PhoneBytes.Pipe.pair(), (b, bFar) = PhoneBytes.Pipe.pair()
        let joint = Joint([aFar, bFar], [ownAddress, peerAddress], lost: lost, swapped: swapped)
        defer { joint.close() }
        let ours = try Adapter(tunnel: a, own: own, peer: peer), theirs = try Adapter(tunnel: b, own: peer, peer: own)
        ours.setMss(mss)
        theirs.setMss(mss)
        let handle = ours.toAsyncHandle(), other = theirs.toAsyncHandle()
        let serving = (0..<connections).map { n in Task { try await serve(try await other.connect(port: 1000 + UInt16(n))) } }
        let started = SuspendingClock.now
        try await within("exchange", 120) { try await exchange(handle, scale: scale) }
        for one in serving { try await one.value }
        print("Swift with Swift, mss \(mss), \(scale) MiB: \(started.duration(to: .now)), packets \(joint.count), lost \(joint.missing)")
        #expect((lost > 0) == (joint.missing.reduce(0, +) > 0))
    }

    /// Who does not read makes the other side pause, and gets everything in the end.
    @Test func slowReader() async throws {
        let (a, aFar) = PhoneBytes.Pipe.pair(), (b, bFar) = PhoneBytes.Pipe.pair()
        let joint = Joint([aFar, bFar], [ownAddress, peerAddress])
        defer { joint.close() }
        let ours = try Adapter(tunnel: a, own: own, peer: peer).toAsyncHandle(), theirs = try Adapter(tunnel: b, own: peer, peer: own).toAsyncHandle()
        let sending = Task { try await serve(try await theirs.connect(port: 7)) }
        let connection = try await ours.engine.connect(7)
        let stream = StreamHandle(ours, connection)
        try await stream.write(Data("s".utf8) + number(8 << 20))
        try await Task.sleep(for: .seconds(1))
        #expect(connection.unread >= Stack.readLimit && connection.unread <= Stack.readLimit + 1 << 20)
        try await within("rest", 60) { try await check(stream, 8 << 20) }
        stream.close()
        try await sending.value
    }

    /// With `vectors_tcp peer <port> 6` running, its port in `JKTCP_PORT`, and perhaps `JKTCP_LOST` and `JKTCP_SWAPPED`.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["JKTCP_PORT"] != nil)) func swiftWithRust() async throws {
        let told = { ProcessInfo.processInfo.environment[$0].flatMap { Int($0) } }
        let (a, aFar) = PhoneBytes.Pipe.pair()
        let rust = try await Socket.connect(host: "127.0.0.1", port: UInt16(told("JKTCP_PORT")!))
        let joint = Joint([aFar, rust], [ownAddress, peerAddress], lost: told("JKTCP_LOST") ?? 0, swapped: told("JKTCP_SWAPPED") ?? 0)
        defer { joint.close() }
        let ours = try Adapter(tunnel: a, own: own, peer: peer)
        ours.setMss(told("JKTCP_MSS") ?? 1220)
        let handle = ours.toAsyncHandle()
        let started = SuspendingClock.now
        try await within("exchange", 120) { try await exchange(handle, scale: told("JKTCP_MIB") ?? 8) }
        print("Swift with Rust: \(started.duration(to: .now)), packets \(joint.count), lost \(joint.missing)")
    }
}
