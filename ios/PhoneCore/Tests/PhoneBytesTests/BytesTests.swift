import Foundation
import Testing
@testable import PhoneBytes

@Test func pipeCarriesBytesBothWaysAndEnds() async throws {
    let (a, b) = Pipe.pair()
    try await a.write(Data([1, 2, 3, 4, 5]))
    #expect(try await b.read(upTo: 2) == Data([1, 2]))
    #expect(try await b.read(exactly: 3) == Data([3, 4, 5]))
    async let later = a.read(upTo: 10)
    try await b.write(Data([9]))
    #expect(try await later == Data([9]))
    a.close()
    #expect(try await b.read(upTo: 1).isEmpty)
    await #expect(throws: Failure.self) { try await b.write(Data([1])) }
}

@Test func waitingReadIsLetGo() async throws {
    let (a, b) = Pipe.pair()
    await #expect(throws: Failure.self) { try await within("read", 0.05) { try await a.read(upTo: 1) } }
    b.close()
}

@Test func plistMessagesAndCheckIn() async throws {
    let (a, b) = Pipe.pair()
    let (ours, phone) = (PlistChannel(a, label: "test"), PlistChannel(b, label: "phone"))
    async let done: Void = ours.rsdCheckin()
    #expect(try await phone.read()["Request"] as? String == "RSDCheckin")
    try await phone.send(["Request": "RSDCheckin"], binary: true)
    try await phone.send(["Request": "StartService"])
    try await done
    try await phone.send(["Error": "InvalidService", "ErrorDescription": "none of that name"])
    do { _ = try await ours.read(); Issue.record("an error was read as an answer") } catch let failure as Failure {
        #expect(failure.why == "InvalidService (none of that name)")
    }
}
