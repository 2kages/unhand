import Foundation
import Testing
@testable import PhoneBytes

@Test func socketsCarryBytesBothWaysAndEnd() async throws {
    let listener = try Listener()
    for host in ["127.0.0.1", "::1"] {
        async let caller = Socket.connect(host: host, port: listener.port)
        let (here, from) = try await listener.accept()
        let there = try await caller
        #expect(from == host)
        #expect(try Interface.all().contains { $0.address == from })
        // More than fits on the way: the writer has to wait for the reader.
        let much = Data((0..<3_000_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        async let sent: Void = there.write(much)
        #expect(try await here.read(exactly: much.count) == much)
        try await sent
        try await here.write(Data([1, 2, 3]))
        #expect(try await there.read(upTo: 10) == Data([1, 2, 3]))
        there.close()
        there.close()
        #expect(try await here.read(upTo: 1).isEmpty)
        await #expect(throws: Failure.self) { try await there.write(Data([1])) }
    }
    listener.close()
}

@Test func whoWaitsForASocketIsLetGo() async throws {
    let listener = try Listener()
    let caller = try await Socket.connect(host: "127.0.0.1", port: listener.port)
    let (here, _) = try await listener.accept()
    await #expect(throws: Failure.self) { try await within("read", 0.05) { try await here.read(upTo: 1) } }
    // Still good after somebody gave up waiting.
    try await caller.write(Data([7]))
    #expect(try await here.read(upTo: 1) == Data([7]))
    let reader = Task { try await here.read(upTo: 1) }
    let taker = Task { try await listener.accept().from }
    try await Task.sleep(for: .milliseconds(30))
    here.close()
    listener.close()
    await #expect(throws: Failure.self) { try await reader.value }
    await #expect(throws: Failure.self) { try await taker.value }
}

@Test func aSocketNobodyHasIsClosed() async throws {
    let listener = try Listener()
    var caller: Socket? = try await Socket.connect(host: "127.0.0.1", port: listener.port)
    let (here, _) = try await listener.accept()
    #expect(caller != nil)
    caller = nil
    #expect(try await within("end", 2) { try await here.read(upTo: 1) }.isEmpty)
}

@Test func nobodyAnswers() async throws {
    let gone = try Listener()
    gone.close()
    await #expect(throws: POSIXError.self) { try await within("connect", 2) { try await Socket.connect(host: "127.0.0.1", port: gone.port) } }
    await #expect(throws: Failure.self) { try await Socket.connect(host: "localhost", port: 1) }
}

@Test func leavesByTheInterfaceItIsBoundTo() async throws {
    let listener = try Listener()
    let loop = try #require(try Interface.all().first { $0.address == "127.0.0.1" })
    #expect(loop.index == if_nametoindex("lo0"))
    _ = try await Socket.connect(host: "127.0.0.1", port: listener.port, interface: loop.index)
    await #expect(throws: (any Error).self) { try await Socket.connect(host: "127.0.0.1", port: listener.port, interface: 9999) }
}

@Test func asksWhatAnInterfaceCountsAs() {
    #expect(Interface.kind("lo0") == 1) // IFRTYPE_FUNCTIONAL_LOOPBACK
    #expect(Interface.kind("nothing0") == nil)
}
