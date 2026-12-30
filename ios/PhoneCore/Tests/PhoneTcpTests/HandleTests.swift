import Foundation
import PhoneBytes
import Testing
@testable import PhoneTcp

/// The other end of the tunnel, by hand: packets as they come, and what the test makes of them.
private final class Wire: @unchecked Sendable {
    let stream: PhoneBytes.Pipe
    private let ours: PhoneBytes.Pipe
    var port: UInt16 = 0
    var isn: UInt32?

    init() { (stream, ours) = PhoneBytes.Pipe.pair() }

    func handle() throws -> AdapterHandle { try Adapter(tunnel: ours, own: own, peer: peer).toAsyncHandle() }

    func packet() async throws -> Data {
        let header = try await stream.read(exactly: 40)
        return header + (try await stream.read(exactly: Int(header[4]) << 8 | Int(header[5])))
    }

    func segment() async throws -> TcpPacket {
        let packet = try await packet()
        #expect(TcpPacket.checksum(packet.dropFirst(40), source: ownAddress, destination: peerAddress) == 0)
        let segment = try TcpPacket.parse(Data(packet.dropFirst(40)))
        port = segment.sourcePort
        if isn == nil { isn = segment.sequenceNumber }
        return segment
    }

    /// Numbers count from the first of each side; ours is `first`.
    func send(_ seq: UInt32, _ ack: UInt32, _ flags: TcpFlags, window: UInt16 = .max, options: Data = Data(), _ payload: Data = Data(), first: UInt32 = 77) async throws {
        let segment = TcpPacket(sourcePort: 58783, destinationPort: port, sequenceNumber: first &+ seq, acknowledgmentNumber: isn! &+ ack, flags: flags,
                                windowSize: window, options: options, payload: payload)
        try await stream.write(Ipv6Packet.create(source: peerAddress, destination: ownAddress, hopLimit: 64, payload: segment.create(source: peerAddress, destination: ownAddress)))
    }

    /// A connection that stands.
    func connected(_ handle: AdapterHandle) async throws -> ByteStream {
        async let stream = handle.connect(port: 58783)
        isn = nil
        _ = try await segment()
        try await send(0, 1, [.syn, .ack])
        #expect(try await segment().flags == .ack)
        return try await stream
    }
}

/// Everything the stack sends until it is silent for a while, as `sent` in the Rust example has it.
private func sent(_ wire: Wire, _ patience: Int) async -> [String] {
    var all: [String] = []
    while var packet = try? await within("packet", Double(all.isEmpty ? patience : min(patience, 60)) / 1000, { try await wire.packet() }) {
        let segment = try! TcpPacket.parse(Data(packet.dropFirst(40)))
        #expect(TcpPacket.checksum(packet.dropFirst(40), source: ownAddress, destination: peerAddress) == 0)
        wire.port = segment.sourcePort
        if wire.isn == nil { wire.isn = segment.sequenceNumber }
        packet.replaceSubrange(40..<42, with: [0, 0])
        packet.replaceSubrange(44..<48, with: withUnsafeBytes(of: (segment.sequenceNumber &- wire.isn!).bigEndian) { Data($0) })
        packet.replaceSubrange(56..<58, with: [0, 0])
        all.append(packet.map { String(format: "%02x", $0) }.joined())
    }
    return all
}

@Suite(.serialized) struct Traces {
    /// The same script for both stacks: ours sends, packet by packet, what the Rust one sent.
    @Test(arguments: Vectors.all.traces) func sendsWhatTheRustStackSends(_ trace: Vectors.Trace) async throws {
        let wire = Wire()
        let handle = try wire.handle()
        var connecting: Task<ByteStream, Error>? = Task { try await handle.connect(port: 58783) } // it holds the stream it made
        var stream: ByteStream?
        var writing: [Task<Void, Error>] = []
        for (n, step) in trace.steps.enumerated() {
            switch step.do {
            case "in":
                try await wire.send(step.seq!, step.ack!, .init(rawValue: step.flags!), window: step.window!, options: Data(hex: step.options!), Data(hex: step.payload!), first: 0)
            case "write": writing.append(Task { [stream] in try await stream!.write(Data(hex: step.data!)) })
            case "drop":
                for one in writing { try await one.value }
                writing = []
                stream = nil
            default: break
            }
            let out = await sent(wire, step.ms ?? 60)
            #expect(out == step.out, "step \(n), \(step.do)")
            if let connected = step.connected {
                stream = try? await connecting?.value
                connecting = nil
                #expect((stream != nil) == connected)
            }
        }
        if trace.name == "order" {
            #expect(try await stream!.read(exactly: 15) == Data([0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14]))
            #expect(try await stream!.read(upTo: 1).isEmpty)
        }
    }
}

@Test func deathOfTheTunnelLetsEverybodyGo() async throws {
    let wire = Wire()
    let handle = try wire.handle()
    let stream = try await wire.connected(handle)
    let read = Task { try await stream.read(upTo: 1) }
    let write = Task { try await stream.write(Data(count: 1 << 20)) } // more than the window
    let connect = Task { try await handle.connect(port: 1) }
    try await Task.sleep(for: .milliseconds(50))
    wire.stream.close()
    await expectFailure("transport closed") { _ = try await read.value }
    await expectFailure("transport closed") { _ = try await write.value }
    await expectFailure("failed to connect: transport closed") { _ = try await connect.value }
    await expectFailure("transport closed") { _ = try await handle.connect(port: 2) }
}

@Test func whatIsNoPacketEndsTheTunnel() async throws {
    let wire = Wire()
    let stream = try await wire.connected(try wire.handle())
    try await wire.stream.write(Data(repeating: 0x45, count: 40))
    await expectFailure("invalid IPv6 packet") { _ = try await stream.read(upTo: 1) }
    await #expect(throws: Failure.self) { while true { _ = try await wire.packet() } }
}

@Test func resetComesAfterTheDataBeforeIt() async throws {
    let wire = Wire()
    let handle = try wire.handle()
    let stream = try await wire.connected(handle)
    let write = Task { try await stream.write(Data(count: 1 << 20)) }
    try await wire.send(1, 1, [.psh, .ack], Data("last words".utf8))
    try await wire.send(11, 1, .rst)
    await expectFailure("connection reset") { _ = try await write.value }
    #expect(try await stream.read(upTo: 4) == Data("last".utf8))
    #expect(try await stream.read(upTo: 100) == Data(" words".utf8))
    await expectFailure("connection reset") { _ = try await stream.read(upTo: 1) }
}

@Test func closingLetsGoAndSaysGoodbye() async throws {
    let wire = Wire()
    let handle = try wire.handle()
    let stream = try await wire.connected(handle)
    let read = Task { try await stream.read(upTo: 1) }
    try await Task.sleep(for: .milliseconds(20))
    stream.close()
    stream.close()
    await expectFailure("closed") { _ = try await read.value }
    await expectFailure("closed") { try await stream.write(Data([1])) }
    #expect(try await wire.segment().flags == [.fin, .ack])
}

@Test func cancelledReadLeavesTheStreamAsItWas() async throws {
    let wire = Wire()
    let handle = try wire.handle()
    let stream = try await wire.connected(handle)
    await expectFailure("read: timed out") { _ = try await within("read", 0.05) { try await stream.read(upTo: 1) } }
    try await wire.send(1, 1, [.psh, .ack], Data([7, 8]))
    #expect(try await stream.read(upTo: 9) == Data([7, 8]))
}

@Test func unansweredCallHoldsUpNobodyAndIsEndedWhenAnswered() async throws {
    let wire = Wire()
    let handle = try wire.handle()
    let call = Task { _ = try await within("call", 0.1) { try await handle.connect(port: 9) } }
    _ = try await wire.segment()
    let (port, isn) = (wire.port, wire.isn)
    let stream = try await wire.connected(handle)
    try await wire.send(1, 1, [.psh, .ack], Data([7]))
    #expect(try await stream.read(upTo: 9) == Data([7]))
    _ = try await wire.segment()
    await expectFailure("call: timed out") { _ = try await call.value }
    (wire.port, wire.isn) = (port, isn)
    try await wire.send(0, 1, [.syn, .ack])
    var last: [TcpFlags] = []
    while last.count < 2 {
        let segment = try await wire.segment()
        if !segment.flags.contains(.syn) { last.append(segment.flags) }
    }
    #expect(last == [.ack, [.fin, .ack]])
}

@Test func lettingGoOfAllClosesTheTunnel() async throws {
    let wire = Wire()
    var handle: AdapterHandle? = try wire.handle()
    var stream: ByteStream? = try await wire.connected(handle!)
    handle = nil
    try await wire.send(1, 1, [.psh, .ack], Data([7]))
    #expect(try await stream!.read(upTo: 9) == Data([7])) // the stream keeps the tunnel
    #expect(try await wire.segment().flags == .ack)
    stream = nil
    #expect(try await wire.segment().flags == [.fin, .ack])
    #expect(try await within("end", 0.5) { try await wire.stream.read(upTo: 1) }.isEmpty)
}

@Test func closingTheHandleEndsItsStreams() async throws {
    let wire = Wire()
    let handle = try wire.handle()
    let stream = try await wire.connected(handle)
    let read = Task { try await stream.read(upTo: 1) }
    try await Task.sleep(for: .milliseconds(20))
    handle.close()
    await expectFailure("adapter closed") { _ = try await read.value }
    await expectFailure("adapter closed") { _ = try await handle.connect(port: 1) }
    #expect(try await within("end", 0.5) { try await wire.stream.read(upTo: 1) }.isEmpty)
}

/// A tunnel that takes nothing until it is closed.
private final class Stuck: ByteStream, @unchecked Sendable {
    private let (ours, other) = PhoneBytes.Pipe.pair(), (room, giver) = PhoneBytes.Pipe.pair()
    private(set) var writes = 0
    func read(upTo max: Int) async throws -> Data { try await ours.read(upTo: max) }
    func write(_ data: Data) async throws {
        writes += 1
        guard try await !room.read(upTo: 1).isEmpty else { throw Failure("closed") }
    }
    func close() { other.close(); giver.close() }
    var isClosed: Bool { get async { (try? await other.write(Data())) == nil } }
}

@Test func stuckTunnelIsNotFilledAndStillCloses() async throws {
    let tunnel = Stuck()
    let handle = try Adapter(tunnel: tunnel, own: own, peer: peer).toAsyncHandle()
    await expectFailure("connect: timed out") { _ = try await within("connect", 0.7) { try await handle.connect(port: 1) } }
    #expect(tunnel.writes == 1)
    handle.close()
    try await Task.sleep(for: .milliseconds(1300))
    #expect(await tunnel.isClosed)
}

/// `Failure` has no equality; its words are what counts.
func expectFailure(_ why: String, sourceLocation: SourceLocation = #_sourceLocation, _ work: () async throws -> Void) async {
    do {
        try await work()
        Issue.record("nothing was thrown, expected: \(why)", sourceLocation: sourceLocation)
    } catch { #expect("\(error)" == why, sourceLocation: sourceLocation) }
}
