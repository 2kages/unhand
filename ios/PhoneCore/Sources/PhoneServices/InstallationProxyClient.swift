// Ported from idevice 0.1.69, src/services/installation_proxy.rs, Copyright (c) 2026 Jackson Coxson, MIT (ios/licenses/idevice-MIT.txt).
import Foundation
import PhoneBytes
import PhoneXPC

/// The installed apps.
public final class InstallationProxyClient: RsdService, @unchecked Sendable {
    public static let rsdServiceName = "com.apple.mobile.installation_proxy.shim.remote"
    private let channel: PlistChannel

    public init(stream: ByteStream) async throws {
        channel = PlistChannel(stream, label: "")
        try await channel.rsdCheckin()
    }

    deinit { channel.stream.close() }

    /// `options`: "ApplicationType", and "ReturnAttributes" for the few fields that are wanted.
    public func browse(_ options: [String: Any]) async throws -> [[String: Any]] {
        try await channel.send(["Command": "Browse", "ClientOptions": options])
        var apps: [[String: Any]] = []
        while true {
            let part = try await channel.read()
            guard let list = part["CurrentList"] as? [Any] else { return apps }
            apps += list.compactMap { $0 as? [String: Any] }
            if part["Status"] as? String == "Complete" { return apps }
        }
    }
}
