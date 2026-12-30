// Ported from idevice 0.1.69, src/services/springboardservices.rs, Copyright (c) 2026 Jackson Coxson, MIT (ios/licenses/idevice-MIT.txt).
import Foundation
import PhoneBytes
import PhoneXPC

public enum InterfaceOrientation: UInt8, Sendable {
    case unknown, portrait, portraitUpsideDown, landscapeRight, landscapeLeft
}

/// The Home Screen's own service.
public final class SpringBoardServicesClient: RsdService, @unchecked Sendable {
    public static let rsdServiceName = "com.apple.springboardservices.shim.remote"
    private let channel: PlistChannel

    public init(stream: ByteStream) async throws {
        channel = PlistChannel(stream, label: "")
        try await channel.rsdCheckin()
    }

    deinit { channel.stream.close() }

    /// How the app in front lies.
    public func getInterfaceOrientation() async throws -> InterfaceOrientation {
        try await channel.send(["command": "getInterfaceOrientation"])
        guard let value = try await channel.read()["interfaceOrientation"] as? UInt64 else { throw Failure("missing interfaceOrientation in response") }
        return UInt8(exactly: value).flatMap(InterfaceOrientation.init) ?? .unknown
    }
}
