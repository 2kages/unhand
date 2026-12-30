// Ported from idevice 0.1.69, src/services/core_device/mod.rs, Copyright (c) 2026 Jackson Coxson, MIT
// (ios/licenses/idevice-MIT.txt).
import Foundation
import PhoneBytes
import PhoneXPC
import struct PhoneXPC.XPCDictionary

extension RemoteXpcClient {
    static func opened(_ stream: ByteStream) async throws -> RemoteXpcClient {
        let client = try await RemoteXpcClient(stream)
        try await client.doHandshake()
        return client
    }
}

func missing(_ field: String) -> Failure { Failure("device response missing required field `\(field)`") }
func malformed(_ field: String) -> Failure { Failure("device response field `\(field)` had an unexpected type or shape") }

/// One of the services that Xcode uses. Each has features, which are called by name.
public struct CoreDeviceServiceClient: Sendable {
    private static let version: XPCObject = [
        "originalComponentsCount": .int64(2),
        "components": [.uint64(629), .uint64(3)],
        "stringValue": "629.3",
    ]
    private let xpc: RemoteXpcClient
    private let newUuid: @Sendable () -> UUID

    public init(stream: ByteStream) async throws {
        try await self.init(stream: stream, newUuid: { UUID() })
    }

    init(stream: ByteStream, newUuid: @escaping @Sendable () -> UUID) async throws {
        xpc = try await .opened(stream)
        self.newUuid = newUuid
    }

    /// What the feature gives back. Throws what the phone says when it refuses.
    public func invoke(_ feature: String, _ input: XPCObject = [:]) async throws -> XPCObject {
        try await invoke(feature, input, action: nil)
    }

    func invoke(_ feature: String, _ input: XPCObject, action: String?) async throws -> XPCObject {
        var request: XPCDictionary = [
            "CoreDevice.CoreDeviceDDIProtocolVersion": .int64(action == nil ? 0 : 2),
            "CoreDevice.action": [:],
            "CoreDevice.coreDeviceVersion": Self.version,
            "CoreDevice.deviceIdentifier": .string(newUuid().uuidString.lowercased()),
            "CoreDevice.featureIdentifier": .string(feature),
            "CoreDevice.input": input,
            "CoreDevice.invocationIdentifier": .string(newUuid().uuidString.lowercased()),
        ]
        request["CoreDevice.actionIdentifier"] = action.map { .string($0) }
        try await xpc.sendObject(.dictionary(request), expectReply: true)
        let answer = try await xpc.recv()
        guard answer.asDictionary != nil else { throw malformed("(root)") }
        if let output = answer["CoreDevice.output"] { return output }
        throw answer["CoreDevice.error"].map { Failure("device returned an error: \($0)") } ?? missing("CoreDevice.output")
    }
}
