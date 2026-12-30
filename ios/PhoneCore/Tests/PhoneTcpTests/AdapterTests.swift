// The tests of jktcp 0.1.8, src/adapter.rs, Copyright (c) 2026 Jackson Coxson, MIT (ios/licenses/jktcp-MIT.txt), and more of
// their kind. The time in them is made up.
import Foundation
import PhoneBytes
import Testing
@testable import PhoneTcp

private struct Bench {
    static let isn: UInt32 = 5000
    var stack = Stack(own: ownAddress, peer: peerAddress)
    var now = Moment.now
    var connection: Connection!

    /// The next packet the stack sends.
    mutating func sent() throws -> TcpPacket? {
        try stack.next(now: now).map { next in
            next.of?.isSending = false
            return try TcpPacket.parse(try #require(try parsed(next.packet)).packet.payload)
        }
    }

    mutating func receive(_ seq: UInt32, _ ack: UInt32, _ flags: TcpFlags, window: UInt16 = .max - 1, options: Data = Data(), _ payload: String = "") {
        stack.received(TcpPacket(sourcePort: 80, destinationPort: connection.hostPort, sequenceNumber: seq, acknowledgmentNumber: ack, flags: flags,
                                 windowSize: window, options: options, payload: Data(payload.utf8)))
    }

    mutating func handshake(window: UInt16 = .max - 1, options: Data = Data()) throws {
        connection = stack.connect(80, now: now)
        let syn = try #require(try sent())
        #expect(syn.flags == .syn && syn.sourcePort == connection.hostPort && syn.destinationPort == 80)
        receive(Self.isn, syn.sequenceNumber &+ 1, [.syn, .ack], window: window, options: options)
        let ack = try #require(try sent())
        #expect(ack.flags == .ack && ack.acknowledgmentNumber == Self.isn + 1 && ack.sequenceNumber == syn.sequenceNumber &+ 1)
        #expect(try sent() == nil)
    }

    mutating func write(_ text: String) { connection.writeBuffer.append(Data(text.utf8)) }

    /// Everything that goes out now, and how much data is in it.
    mutating func sentBytes() throws -> [Int] {
        var all: [Int] = []
        while let packet = try sent() { all.append(packet.payload.count) }
        return all
    }

    var why: String? { if case .error(let failure) = connection.status { failure.why } else { nil } }
}

@Test func retransmitFiresAfterRto() throws {
    var bench = Bench()
    try bench.handshake()
    bench.write("hello")
    let first = try #require(try bench.sent())
    #expect(first.payload == Data("hello".utf8) && first.flags == [.psh, .ack])
    bench.now += .milliseconds(199)
    #expect(try bench.sent() == nil)
    bench.now += .milliseconds(1)
    let second = try #require(try bench.sent())
    #expect(second.payload == first.payload && second.sequenceNumber == first.sequenceNumber)
}

@Test func connectionKilledAfterMaxRetries() throws {
    var bench = Bench()
    try bench.handshake()
    bench.write("data")
    _ = try bench.sent()
    for i in 0...maxRetries {
        bench.now += initialRto * (1 << i) - .milliseconds(1)
        #expect(try bench.sent() == nil)
        bench.now += .milliseconds(1)
        let packet = try #require(try bench.sent())
        #expect(packet.flags == (i < maxRetries ? [.psh, .ack] : [.fin, .ack]))
    }
    #expect(bench.why == "timed out")
    #expect(!bench.stack.needsClock && bench.stack.connections.isEmpty)
}

@Test func ackClearsUnackedQueue() throws {
    var bench = Bench()
    bench.stack.sendWindow = 5
    try bench.handshake()
    bench.write("first")
    let first = try #require(try bench.sent())
    bench.write("secnd")
    #expect(try bench.sent() == nil)
    bench.receive(Bench.isn + 1, first.sequenceNumber &+ 5, .ack)
    let second = try #require(try bench.sent())
    #expect(second.payload == Data("secnd".utf8) && second.sequenceNumber == first.sequenceNumber &+ 5)
}

@Test func slidingWindowSendsMultipleSegments() throws {
    var bench = Bench()
    (bench.stack.mss, bench.stack.sendWindow) = (10, 40)
    try bench.handshake()
    bench.write(String(repeating: "x", count: 35))
    #expect(try bench.sentBytes() == [10, 10, 10, 5])
}

@Test func sendWindowCapsInFlightBytes() throws {
    var bench = Bench()
    (bench.stack.mss, bench.stack.sendWindow) = (10, 20)
    try bench.handshake()
    bench.write(String(repeating: "x", count: 50))
    #expect(try bench.sentBytes() == [10, 10])
}

@Test func synAdvertisesWindowScale() throws {
    var bench = Bench()
    _ = bench.stack.connect(80, now: bench.now)
    #expect(parseWindowScale(try #require(try bench.sent()).options) == ourWscale)
}

@Test func peerWindowScaleIsHonored() throws {
    var bench = Bench()
    bench.stack.mss = 10
    try bench.handshake(window: 2, options: windowScaleOption(4))
    bench.write(String(repeating: "a", count: 100))
    #expect(try bench.sentBytes() == [10, 10, 10, 2])
}

@Test func outOfOrderPacketDropped() throws {
    var bench = Bench()
    try bench.handshake()
    bench.receive(Bench.isn + 100, 0, [.psh, .ack], "ooo")
    #expect(bench.connection.take(100) == nil)
    #expect(try bench.sent()?.acknowledgmentNumber == Bench.isn + 1)
}

@Test func duplicatePacketReackedNotBuffered() throws {
    var bench = Bench()
    try bench.handshake()
    for expected in [Data("hi".utf8), nil] {
        bench.receive(Bench.isn + 1, 0, [.psh, .ack], "hi")
        #expect(try bench.sent()?.acknowledgmentNumber == Bench.isn + 3)
        #expect(bench.connection.take(100) == expected)
    }
}

@Test func unansweredCallsAreMadeAgainAndGivenUp() throws {
    var bench = Bench()
    bench.connection = bench.stack.connect(80, now: bench.now)
    let first = try #require(try bench.sent())
    bench.now += .milliseconds(199)
    bench.stack.tend(now: bench.now)
    #expect(try bench.sent() == nil)
    bench.now += .milliseconds(1)
    bench.stack.tend(now: bench.now)
    #expect(try bench.sent()?.sequenceNumber == first.sequenceNumber)
    bench.now += .seconds(10)
    bench.stack.tend(now: bench.now)
    #expect(try bench.sent() == nil)
    #expect(bench.why == "SYN timed out" && !bench.stack.needsClock)
}

@Test func muchUnreadDataShutsTheWindowUntilItIsRead() throws {
    var bench = Bench()
    try bench.handshake()
    let part = String(repeating: "z", count: 1 << 15)
    var seq = Bench.isn + 1
    for i in 1...64 {
        bench.receive(seq, 0, [.psh, .ack], part)
        seq += 1 << 15
        #expect(try bench.sent()?.windowSize == (i < 64 ? .max - 1 : 0))
    }
    var opened: [Int] = []
    while bench.connection.take(1 << 14) != nil {
        bench.stack.hasRead(bench.connection)
        while let packet = try bench.sent() {
            #expect(packet.flags == .ack && packet.windowSize == .max - 1 && packet.acknowledgmentNumber == seq)
            opened.append(bench.connection.unread)
        }
    }
    #expect(opened == [Stack.readLimit / 2])
}

@Test func connectionsTakeTurns() throws {
    var bench = Bench()
    bench.stack.mss = 10
    try bench.handshake()
    let first = bench.connection!
    try bench.handshake()
    let second = bench.connection!
    first.writeBuffer = Data(count: 30)
    second.writeBuffer = Data(count: 20)
    var order: [Bool] = []
    while let packet = try bench.sent() { order.append(packet.sourcePort == first.hostPort) }
    #expect(order == [true, false, true, false, true])
}

@Test func queueKeepsItsOrder() {
    var queue = Queue<Int>()
    var next = 0
    for i in 0..<1000 {
        queue.append(i)
        if i % 3 > 0 { #expect(queue.popFirst() == next); next += 1 }
    }
    #expect(queue.count == 1000 - next && queue.first == next)
    while let one = queue.popFirst() { #expect(one == next); next += 1 }
    #expect(next == 1000 && queue.count == 0)
}
