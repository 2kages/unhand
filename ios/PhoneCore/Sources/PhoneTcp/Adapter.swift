// Ported from jktcp 0.1.8, src/adapter.rs, Copyright (c) 2026 Jackson Coxson, MIT (ios/licenses/jktcp-MIT.txt).
//
// The stack is made for a tunnel that loses nothing. It still sends again what is not acknowledged, but takes data only in
// order, and what it has sent when a connection is closed is not sent again.
import Foundation
import PhoneBytes

/// How often a segment is sent again before the connection counts as dead.
let maxRetries = 5
/// How long the first acknowledgment may take. Twice as long after each retry.
let initialRto = Duration.milliseconds(200)
let ourWscale: UInt8 = 8

/// Stands still while the device sleeps, or every connection would be too late after it.
typealias Moment = SuspendingClock.Instant

/// TCP over IP packets that travel through `tunnel`. Set it up, then go on with `toAsyncHandle()`.
public final class Adapter {
    let tunnel: ByteStream
    var stack: Stack

    /// `own`, `peer`: the IPv6 addresses of the two ends of the tunnel.
    public init(tunnel: ByteStream, own: String, peer: String) throws {
        guard let own = Ipv6Packet.address(own), let peer = Ipv6Packet.address(peer) else { throw Failure("tunnel address") }
        self.tunnel = tunnel
        stack = Stack(own: own, peer: peer)
    }

    /// The most data in one segment: the tunnel's MTU less 60 for the headers.
    public func setMss(_ mss: Int) { stack.mss = mss }

    public func toAsyncHandle() -> AdapterHandle { AdapterHandle(self) }
}

/// First in, first out.
struct Queue<Element> {
    private var items: [Element?] = []
    private var head = 0

    var count: Int { items.count - head }
    var first: Element? { head < items.count ? items[head] : nil }

    mutating func append(_ item: Element) { items.append(item) }

    mutating func popFirst() -> Element? {
        guard head < items.count else { return nil }
        defer {
            items[head] = nil
            head += 1
            if head >= 32, head * 2 >= items.count { items.removeFirst(head); head = 0 }
        }
        return items[head]
    }

    mutating func replaceFirst(_ item: Element) { items[head] = item }
}

final class Connection {
    enum Status {
        case waitingForSyn, connected
        /// The other side has sent all it had to.
        case ended
        case error(Failure)
    }

    struct Segment {
        let seq: UInt32
        let data: Data
        var sentAt: Moment
        var retries = 0

        func isTimedOut(_ now: Moment) -> Bool { sentAt.duration(to: now) >= initialRto * (1 << min(retries, 6)) }
    }

    let hostPort, peerPort: UInt16
    /// The next number we send.
    var seq = UInt32.random(in: 0...UInt32.max)
    /// The next number we expect.
    var ack: UInt32 = 0
    var status = Status.waitingForSyn
    var hasConnected = false
    /// Nobody waits for it to be connected any more.
    var isAbandoned = false
    let started: Moment
    var synSentAt: Moment

    var readBuffer = Queue<Data>()
    var unread = 0
    /// The other side was told to send nothing more for now.
    var isShut = false

    var writeBuffer = Data()
    /// A segment of it has been given out by `Stack.next` and is not yet through the tunnel's `write`.
    var isSending = false
    /// Sent, but not acknowledged, in the order sent.
    var unacked = Queue<Segment>()
    var bytesInFlight = 0
    var peerWindow = 0
    var peerWscale: UInt8 = 0

    let readable = Waiter(), writable = Waiter()

    init(hostPort: UInt16, peerPort: UInt16, now: Moment) {
        (self.hostPort, self.peerPort, started, synSentAt) = (hostPort, peerPort, now, now)
    }

    /// Received data, at most `max` bytes of it.
    func take(_ max: Int) -> Data? {
        guard let first = readBuffer.first else { return nil }
        let part = first.prefix(max)
        if part.count == first.count { _ = readBuffer.popFirst() } else { readBuffer.replaceFirst(first.dropFirst(part.count)) }
        unread -= part.count
        return Data(part)
    }

    /// Nothing is sent on it again. What was received before can still be read.
    func end(_ status: Status) {
        self.status = status
        unacked = Queue()
        bytesInFlight = 0
        writeBuffer = Data()
        readable.wake()
        writable.wake()
    }
}

/// `a` comes before `b`, in numbers that start again at 0 after the last.
func seqLt(_ a: UInt32, _ b: UInt32) -> Bool { Int32(bitPattern: b &- a) > 0 }
func seqLte(_ a: UInt32, _ b: UInt32) -> Bool { Int32(bitPattern: b &- a) >= 0 }

/// All connections of a tunnel, without the tunnel: packets go in at `received` and come out at `next`.
struct Stack {
    /// Unread data of one connection at which its other side is told to pause. `jktcp` has no such end, but a tunnel
    /// extension has little memory.
    static let readLimit = 2 << 20

    let own, peer: Data
    var mss = 1280 - 40 - 20
    var sendWindow = 1 << 20
    private(set) var connections: [Connection] = []
    /// Whole packets that go out before any data.
    private(set) var outbox = Queue<Data>()

    init(own: Data, peer: Data) { (self.own, self.peer) = (own, peer) }

    /// Something has to be done after a while even if no packet comes.
    var needsClock: Bool {
        connections.contains { c in
            if case .waitingForSyn = c.status { return true }
            return c.unacked.count > 0
        }
    }

    mutating func connect(_ port: UInt16, now: Moment) -> Connection {
        var hostPort: UInt16
        repeat { hostPort = .random(in: 1024...UInt16.max) } while connections.contains { $0.hostPort == hostPort }
        let connection = Connection(hostPort: hostPort, peerPort: port, now: now)
        connections.append(connection)
        sendSyn(connection)
        return connection
    }

    /// Ends it from our side. What is still in its write buffer is lost.
    mutating func close(_ c: Connection, as status: Connection.Status = .error(Failure("closed"))) {
        guard let i = connections.firstIndex(where: { $0 === c }) else { return }
        connections.remove(at: i)
        outbox.append(packet(c, c.seq, [.fin, .ack]))
        c.end(status)
    }

    /// Ends all without a word to the other side.
    mutating func fail(_ why: Failure) {
        for c in connections { c.end(.error(why)) }
        connections = []
    }

    /// Makes room for more after data was read.
    mutating func hasRead(_ c: Connection) {
        guard c.isShut, c.unread <= Self.readLimit / 2, case .connected = c.status else { return }
        outbox.append(packet(c, c.seq, .ack))
    }

    /// The next packet to send, and the connection whose data is in it if it goes out for the first time. To be asked for
    /// only when the one before is through: a segment's time runs from here.
    mutating func next(now: Moment) -> (packet: Data, of: Connection?)? {
        if let packet = outbox.popFirst() { return (packet, nil) }
        for c in connections {
            // Only the oldest is sent again. The others follow when it is acknowledged, if they are missing too.
            guard var segment = c.unacked.first, segment.isTimedOut(now) else { continue }
            guard segment.retries < maxRetries else {
                close(c, as: .error(Failure("timed out")))
                return outbox.popFirst().map { ($0, nil) }
            }
            segment.retries += 1
            segment.sentAt = now
            c.unacked.replaceFirst(segment)
            return (packet(c, segment.seq, [.psh, .ack], segment.data), nil)
        }
        for (i, c) in connections.enumerated() {
            let count = min(c.writeBuffer.count, mss, min(sendWindow, c.peerWindow) - c.bytesInFlight)
            guard count > 0, case .connected = c.status else { continue }
            let data = Data(c.writeBuffer.prefix(count))
            c.writeBuffer = count == c.writeBuffer.count ? Data() : c.writeBuffer.dropFirst(count)
            let packet = packet(c, c.seq, [.psh, .ack], data)
            c.unacked.append(.init(seq: c.seq, data: data, sentAt: now))
            c.bytesInFlight += count
            c.seq &+= UInt32(count)
            c.isSending = true
            // Whoever has sent goes to the end of the line, so that much data on one does not hold up another.
            connections.append(connections.remove(at: i))
            return (packet, c)
        }
        return nil
    }

    /// What is due after a packet came, or after a while without one: calls that were not answered for `patience` are made
    /// again, connections that are over are let go.
    mutating func tend(now: Moment, patience: Duration = initialRto) {
        for c in connections {
            switch c.status {
            case .waitingForSyn:
                if c.started.duration(to: now) > .seconds(10) {
                    connections.removeAll { $0 === c }
                    c.end(.error(Failure("SYN timed out")))
                } else if c.synSentAt.duration(to: now) >= patience {
                    c.synSentAt = now
                    sendSyn(c)
                }
            case .connected:
                if c.isAbandoned { close(c) }
            case .ended, .error:
                // Also after a reset. One that never came about gets no goodbye.
                if c.hasConnected { close(c, as: c.status) } else { connections.removeAll { $0 === c } }
            }
        }
    }

    mutating func received(_ segment: TcpPacket) {
        guard let c = connections.first(where: { $0.hostPort == segment.destinationPort }) else { return }
        if segment.flags.contains(.ack) {
            while let first = c.unacked.first, seqLte(first.seq &+ UInt32(first.data.count), segment.acknowledgmentNumber) {
                _ = c.unacked.popFirst()
                c.bytesInFlight -= first.data.count
            }
        }
        if !segment.flags.contains(.syn) { c.peerWindow = Int(segment.windowSize) << c.peerWscale }
        if segment.flags.contains(.rst) { return c.end(.error(Failure("connection reset"))) }

        switch c.status {
        case .waitingForSyn:
            guard segment.flags.isSuperset(of: [.syn, .ack]) else { return }
            // A SYN counts as one, theirs and ours.
            c.ack = segment.sequenceNumber &+ 1
            c.seq &+= 1
            c.peerWscale = parseWindowScale(segment.options) ?? 0
            c.peerWindow = Int(segment.windowSize) << c.peerWscale
            (c.status, c.hasConnected) = (.connected, true)
            c.readable.wake()
            outbox.append(packet(c, c.seq, .ack))
        case .connected:
            let end = segment.sequenceNumber &+ UInt32(segment.payload.count)
            let isFin = segment.flags.contains(.fin)
            let isKeepAlive = segment.payload.isEmpty && !isFin && segment.sequenceNumber &+ 1 == c.ack
            if !segment.payload.isEmpty, seqLte(segment.sequenceNumber, c.ack), seqLt(c.ack, end) {
                let new = segment.payload.dropFirst(Int(c.ack &- segment.sequenceNumber))
                c.readBuffer.append(new)
                c.unread += new.count
                c.ack = end
                c.readable.wake()
            }
            if isFin, end == c.ack {
                c.ack &+= 1
                c.end(.ended)
            }
            // Data that was here before or comes too early is dropped; the acknowledgment tells what we have.
            if isKeepAlive || isFin || !segment.payload.isEmpty { outbox.append(packet(c, c.seq, .ack)) }
        case .ended, .error: break
        }
    }

    // MARK: - Packets

    private mutating func sendSyn(_ c: Connection) {
        let syn = TcpPacket(sourcePort: c.hostPort, destinationPort: c.peerPort, sequenceNumber: c.seq, acknowledgmentNumber: 0,
                            flags: .syn, windowSize: UInt16.max - 1, options: windowScaleOption(ourWscale))
        outbox.append(wrap(syn))
    }

    private func packet(_ c: Connection, _ seq: UInt32, _ flags: TcpFlags, _ payload: Data = Data()) -> Data {
        c.isShut = c.unread >= Self.readLimit
        return wrap(TcpPacket(sourcePort: c.hostPort, destinationPort: c.peerPort, sequenceNumber: seq, acknowledgmentNumber: c.ack,
                              flags: flags, windowSize: c.isShut ? 0 : UInt16.max - 1, payload: payload))
    }

    private func wrap(_ segment: TcpPacket) -> Data {
        Ipv6Packet.create(source: own, destination: peer, payload: segment.create(source: own, destination: peer))
    }
}
