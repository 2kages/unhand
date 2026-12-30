import Foundation
import PhoneBytes
import PhoneXPC
import Testing
@testable import PhoneServices

private let time: UInt64 = 0x0011_2233_4455_6677

/// The random UUIDs that the Rust code put into its request, in order, for our request to have the same.
private func uuids(_ vector: Vector) -> @Sendable () -> UUID {
    let written = String(decoding: Data(hex: vector["written"] as! String), as: UTF8.self)
    let found = written.matches(of: #/[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}/#).map { UUID(uuidString: String($0.output.0))! }
    let next = Next(found)
    return { next.take() }
}

private final class Next: @unchecked Sendable {
    private var all: [UUID]
    init(_ all: [UUID]) { self.all = all }
    func take() -> UUID { all.removeFirst() }
}

@Test func servicesHaveTheNamesOfTheRustCode() throws {
    let names = try #require(try vectors("services", "names", in: .module).first?["names"] as? [String])
    #expect(names == [
        AppServiceClient.rsdServiceName, ScreenCaptureServiceClient.rsdServiceName, IndigoHidClient.rsdServiceName, UniversalHidServiceClient.rsdServiceName,
        PasteboardServiceClient.rsdServiceName, InstallationProxyClient.rsdServiceName, SpringBoardServicesClient.rsdServiceName,
    ])
}

@Test func processesAreListed() async throws {
    for vector in try vectors("services", "processes", in: .module) {
        try await replay(vector) { stream in
            let apps = AppServiceClient(try await CoreDeviceServiceClient(stream: stream, newUuid: uuids(vector)))
            return try await apps.listProcesses().map { ["pid": $0.pid, "file": $0.executableUrl ?? NSNull()] as [String: Any] }
        }
    }
}

@Test func processesAreSentSignals() async throws {
    for vector in try vectors("services", "signals", in: .module) {
        try await replay(vector) { stream in
            try await AppServiceClient(try await CoreDeviceServiceClient(stream: stream, newUuid: uuids(vector))).sendSignal(pid: 345, signal: 9)
            return ["pid": 345, "signal": 9]
        }
    }
}

@Test func featuresAreCalledByName() async throws {
    func launch(_ link: String?) -> XPCObject {
        var options: [(String, XPCObject)] = [
            ("arguments", []), ("environmentVariables", [:]), ("standardIOUsesPseudoterminals", true), ("startStopped", false), ("terminateExisting", false),
            ("user", ["active": true]), ("platformSpecificOptions", .data(Data(#"<plist version="1.0"><dict/></plist>"#.utf8))),
        ]
        if let link { options.append(("payloadURL", ["relative": .string(link)])) }
        options.append(("installationResult", [
            "applicationBundleId": "com.apple.mobilesafari", "installationURL": ["relative": "file:///"],
            "databaseUUID": .uuid(UUID(uuidString: "00000000-0000-0000-0000-000000000000")!), "databaseSequenceNumber": .uint64(0), "_persistentIdentifier": .data(Data()),
        ]))
        return [
            "applicationSpecifier": ["bundleIdentifier": ["_0": "com.apple.mobilesafari"]],
            "options": .dictionary(options.reduce(into: [:]) { $0[$1.0] = $1.1 }),
            "standardIOIdentifiers": [:],
        ]
    }
    for var vector in try vectors("services", "calls", in: .module) {
        let name = vector["name"] as! String
        // Each language writes down in its own way what the phone said.
        if name == "refused" { vector["error"] = "device returned an error: {code: 5}" }
        try await replay(vector) { stream in
            let service = try await CoreDeviceServiceClient(stream: stream, newUuid: uuids(vector))
            switch name {
            case "launch": return try await service.invoke("com.apple.coredevice.feature.launchapplication", launch(nil)).plain
            case "launch with a link": return try await service.invoke("com.apple.coredevice.feature.launchapplication", launch("https://example.com/?q=ảnh")).plain
            default: return try await service.invoke("com.apple.coredevice.feature.getdisplayinfo").plain
            }
        }
    }
}

@Test func picturesAreTaken() async throws {
    for vector in try vectors("services", "screenshots", in: .module) {
        try await replay(vector) { stream in
            let camera = ScreenCaptureServiceClient(try await CoreDeviceServiceClient(stream: stream, newUuid: uuids(vector)))
            return try await camera.takeScreenshot(vector["name"] as? String == "jpeg" ? .jpeg : .png).hex
        }
    }
}

@Test func touchReportsAreThoseOfTheRustCode() throws {
    for vector in try vectors("services", "reports", in: .module) {
        let contacts = (vector["contacts"] as! [[NSNumber]]).map { TouchscreenContact(identity: $0[0].uint8Value, touching: $0[1].boolValue, x: $0[2].uint16Value, y: $0[3].uint16Value) }
        do {
            #expect(try buildMultitouchReport(contacts, timestamp: time).hex == vector["report"] as? String)
        } catch let failure as Failure { #expect(failure.why == vector["error"] as? String) }
    }
}

private let touches: [[TouchscreenContact]] = {
    func at(_ identity: UInt8, _ touching: Bool, _ x: UInt16, _ y: UInt16) -> TouchscreenContact { TouchscreenContact(identity: identity, touching: touching, x: x, y: y) }
    return [
        [at(2, true, 0, 0)], [at(2, true, 32768, 12345)], [at(2, false, 65535, 65535)], [at(2, true, 0x1234, 0x5678), at(3, true, 0x9abc, 0xdef0)],
        [at(2, true, 1, 2), at(3, false, 3, 4)], [], (0..<5).map { at($0, $0 % 2 == 0, 100 * UInt16($0), 200) },
    ]
}()

@Test func fingersAndKeysAreSentAsTheRustCodeDoes() async throws {
    for vector in try vectors("services", "hands", in: .module) {
        try await replay(vector) { stream in
            if vector["name"] as? String == "keys" {
                let keys = try await IndigoHidClient(stream: stream)
                for code: UInt64 in [0xE3, 0x04, 0x19, 0x28, 0x2A, 0x4F, 0x50, 0x51] {
                    try await keys.sendKeyboard(usageCode: code, .down)
                    try await keys.sendKeyboard(usageCode: code, .up)
                }
                for code: UInt64 in [0x40, 0x30, 0xE9, 0xEA] {
                    try await keys.sendButton(usagePage: 0x0C, usageCode: code, .down)
                    try await keys.sendButton(usagePage: 0x0C, usageCode: code, .up)
                }
            } else {
                let touch = try await UniversalHidServiceClient(stream: stream)
                for n in 0..<(vector["name"] as? String == "touches" ? touches.count : 400) { try await touch.sendMultitouch(touches[n % touches.count], timestamp: time) }
            }
            return nil
        }
    }
}

// The tests of hid.rs, for the reports that are ported.

@Test func multitouchReportLayout() throws {
    let r = try buildMultitouchReport([.init(identity: 2, touching: true, x: 0x1234, y: 0x5678), .init(identity: 3, touching: false, x: 0x9ABC, y: 0xDEF0)], timestamp: 0x0102030405)
    #expect(r.count == 58)
    #expect(r[..<3].hex == "090205" && r[3..<8].hex == "c234127856" && r[8..<13].hex == "03bc9af0de")
    #expect(r[13..<40] == Data(count: 27) && r[40..<44].hex == "02000000" && r[44..<50].hex == "050403020100" && r[50...] == Data(count: 8))
}

@Test func timestampIsTruncatedTo48Bits() throws {
    let r = try buildMultitouchReport([], timestamp: .max)
    #expect(r[44..<50].hex == "ffffffffffff" && r[50...] == Data(count: 8))
}

@Test func multitouchReportAcceptsFiveContactsAndNone() throws {
    let five = try buildMultitouchReport((0..<5).map { .init(identity: $0, touching: true, x: UInt16($0), y: UInt16($0)) }, timestamp: 0)
    #expect(five[..<3].hex == "090505" && five[23] == 0xC4)
    let none = try buildMultitouchReport([], timestamp: 0)
    #expect(none[..<3].hex == "090005" && none[3..<40] == Data(count: 37))
}

@Test func theClipboardIsReadAndWritten() async throws {
    for vector in try vectors("services", "clipboard", in: .module) {
        try await replay(vector) { stream in
            let board = try await PasteboardServiceClient(stream: stream)
            guard (vector["name"] as! String).hasPrefix("copy") else { return try await board.getText(threshold: 200_000) }
            try await board.setText(vector["answer"] as! String)
            return vector["answer"]
        }
    }
}

/// What was written, each message after its length.
private func messages(_ bytes: Data) throws -> [NSDictionary] {
    var (all, rest): ([NSDictionary], Data) = ([], bytes)
    while !rest.isEmpty {
        let count = rest.prefix(4).reduce(0) { $0 << 8 | Int($1) }
        all.append(try #require(try PropertyListSerialization.propertyList(from: Data(rest.dropFirst(4).prefix(count)), format: nil) as? NSDictionary))
        rest = rest.dropFirst(4 + count)
    }
    return all
}

@Test func theOlderServicesAreAskedTheSame() async throws {
    for vector in try vectors("services", "older", in: .module) {
        let name = vector["name"] as! String
        let stream = Script(Data(hex: vector["inbound"] as! String), step: 11)
        do {
            let answer: Any = if name.hasPrefix("apps") {
                try await InstallationProxyClient(stream: stream).browse(["ApplicationType": "Any", "ReturnAttributes": ["CFBundleIdentifier", "Path"]]).map { $0["CFBundleIdentifier"]! }
            } else {
                try await SpringBoardServicesClient(stream: stream).getInterfaceOrientation().rawValue
            }
            #expect(vector["error"] == nil && same(answer, vector["answer"]), "\(name): \(answer)")
        } catch let failure as Failure { #expect(vector["error"] != nil, "\(name): \(failure)") }
        #expect(try messages(stream.written) == messages(Data(hex: vector["written"] as! String)), "\(name)")
        #expect(stream.isClosed, "\(name): still open")
    }
}

@Test func anAppIsFoundAndEnded() async throws {
    let phone = Phone([
        1: Phone.list([AppServiceClient.rsdServiceName: 2, InstallationProxyClient.rsdServiceName: 3]),
        2: { try await Peer { asked, _ in
            #expect(asked["CoreDevice.CoreDeviceDDIProtocolVersion"] == .int64(0))
            if asked["CoreDevice.featureIdentifier"] == "com.apple.coredevice.feature.listprocesses" {
                return ["CoreDevice.output": ["processTokens": .array((1...3000).map { ["processIdentifier": .int64($0), "executableURL": ["relative": .string("file:///\($0)")]] })]]
            }
            let input = asked["CoreDevice.input"]
            return ["CoreDevice.output": ["process": input!["process"]!, "signal": input!["signal"]!, "deviceTimestamp": .date(nanoseconds: 1)]]
        }.serve($0) },
        3: { stream in
            let channel = PlistChannel(stream, label: "phone")
            #expect(try await channel.read()["Request"] as? String == "RSDCheckin")
            for name in ["RSDCheckin", "StartService"] { try await channel.send(["Request": name]) }
            #expect(try await channel.read()["Command"] as? String == "Browse")
            try await channel.send(["CurrentList": [["CFBundleIdentifier": "a"]], "Status": "Complete"], binary: true)
        },
    ])
    let services = RsdServices(try await RsdHandshake(stream: phone.connect(port: 1)), through: phone)
    let apps: AppServiceClient = try await within("service", 5) { try await services.connect() }
    let all = try await within("processes", 5) { try await apps.listProcesses() }
    #expect(all.count == 3000 && all.last?.executableUrl == "file:///3000")
    try await within("signal", 5) { try await apps.sendSignal(pid: all[7].pid, signal: 9) }
    let list = try await services.connect(InstallationProxyClient.self)
    #expect(try await within("apps", 5) { try await list.browse(["ApplicationType": "Any"]) }.count == 1)
}
