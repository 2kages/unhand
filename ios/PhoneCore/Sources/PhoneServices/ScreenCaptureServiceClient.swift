// Ported from idevice 0.1.69, src/services/core_device/screencaptureservices.rs, Copyright (c) 2026 Jackson Coxson, MIT
// (ios/licenses/idevice-MIT.txt).
import Foundation
import PhoneBytes
import PhoneXPC

public enum ImageFormat: String, Sendable {
    case png, jpeg
}

/// Pictures of the screen.
public struct ScreenCaptureServiceClient: RsdService {
    public static let rsdServiceName = "com.apple.coredevice.screencaptureservice"
    private let service: CoreDeviceServiceClient

    public init(stream: ByteStream) async throws { service = try await CoreDeviceServiceClient(stream: stream) }
    init(_ service: CoreDeviceServiceClient) { self.service = service }

    /// The phone's own display, as an image file.
    public func takeScreenshot(_ format: ImageFormat = .png) async throws -> Data {
        let answer = try await service.invoke(
            "com.apple.coredevice.feature.capturescreenshot", ["requestedFormat": .string(format.rawValue)], action: "com.apple.coredevice.action.capturescreenshot")
        guard let image = answer["image"]?.asData else { throw missing("image") }
        return image
    }
}
