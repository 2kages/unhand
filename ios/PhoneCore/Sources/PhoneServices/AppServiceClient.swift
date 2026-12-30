// Ported from idevice 0.1.69, src/services/core_device/app_service.rs, Copyright (c) 2026 Jackson Coxson, MIT
// (ios/licenses/idevice-MIT.txt).
import Foundation
import PhoneBytes
import PhoneXPC

/// A running process.
public struct ProcessToken: Equatable, Sendable {
    public let pid: UInt32
    /// The file it runs, as a file URL.
    public let executableUrl: String?

    init?(_ object: XPCObject) {
        guard let pid = object["processIdentifier"]?.asUnsignedInteger.flatMap(UInt32.init(exactly:)) else { return nil }
        let url = object["executableURL"]
        executableUrl = url?["relative"]?.asString
        guard url == nil || executableUrl != nil else { return nil }
        self.pid = pid
    }
}

/// What runs on the phone.
public struct AppServiceClient: RsdService {
    public static let rsdServiceName = "com.apple.coredevice.appservice"
    private let service: CoreDeviceServiceClient

    public init(stream: ByteStream) async throws { service = try await CoreDeviceServiceClient(stream: stream) }
    init(_ service: CoreDeviceServiceClient) { self.service = service }

    public func listProcesses() async throws -> [ProcessToken] {
        let answer = try await service.invoke("com.apple.coredevice.feature.listprocesses")
        let all = answer["processTokens"]?.asArray
        guard let all, case let tokens = all.compactMap(ProcessToken.init), tokens.count == all.count else {
            throw Failure("missing or unparsable processTokens in list processes response")
        }
        return tokens
    }

    /// Signal 9 ends a process.
    public func sendSignal(pid: UInt32, signal: UInt32) async throws {
        let answer = try await service.invoke("com.apple.coredevice.feature.sendsignaltoprocess", [
            "process": ["processIdentifier": .int64(Int64(pid))],
            "signal": .int64(Int64(signal)),
        ])
        guard answer["process"].flatMap(ProcessToken.init) != nil, case .date? = answer["deviceTimestamp"], answer["signal"]?.asUnsignedInteger != nil else {
            throw Failure("failed to parse signal response")
        }
    }
}
