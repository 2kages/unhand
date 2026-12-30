// Ported from idevice 0.1.69, src/services/core_device/hid.rs, Copyright (c) 2026 Jackson Coxson, MIT (ios/licenses/idevice-MIT.txt).
import Foundation
import PhoneBytes
import PhoneXPC

public enum ButtonState: UInt64, Sendable {
    case down = 1, up = 2
}

/// Keys and the phone's own buttons, one change at a time.
public struct IndigoHidClient: RsdService {
    public static let rsdServiceName = "com.apple.coredevice.hid.indigo"
    private let xpc: RemoteXpcClient

    public init(stream: ByteStream) async throws { xpc = try await .opened(stream) }

    /// `usagePage` 0x0C: media keys, volume, home, lock.
    public func sendButton(usagePage: UInt64, usageCode: UInt64, _ state: ButtonState) async throws {
        try await send("IndigoButtonEvent", "com.apple.coredevice.feature.remote.hid.button", [
            "state": .uint64(state.rawValue), "usagePage": .uint64(usagePage), "usageCode": .uint64(usageCode),
        ])
    }

    /// A key of a US keyboard by its number on the HID keyboard page: 0x04 is A, 0xE3 is Command.
    public func sendKeyboard(usageCode: UInt64, _ state: ButtonState) async throws {
        try await send("IndigoKeyboardButtonEvent", "com.apple.coredevice.feature.remote.hid.keyboard", [
            "usageCode": .uint64(usageCode), "state": .uint64(state.rawValue),
        ])
    }

    /// The phone gives no answer to these.
    private func send(_ type: String, _ feature: String, _ payload: XPCObject) async throws {
        try await xpc.sendObject(["messageType": .string(type), "payload": payload, "featureIdentifier": .string(feature)], expectReply: false)
    }
}

/// A finger on the touchscreen.
public struct TouchscreenContact: Equatable, Sendable {
    /// 0 to 4, the same as long as the finger is down.
    public var identity: UInt8
    /// False once: when the finger is lifted, at the place where it was.
    public var touching: Bool
    /// From 0, left and top, to 65535.
    public var x: UInt16
    public var y: UInt16

    public init(identity: UInt8, touching: Bool, x: UInt16, y: UInt16) {
        (self.identity, self.touching, self.x, self.y) = (identity, touching, x, y)
    }
}

/// Fingers on the touchscreen.
public struct UniversalHidServiceClient: RsdService {
    public static let rsdServiceName = "com.apple.coredevice.hid.universalhidservice"
    private static let mainTouchscreen: UInt64 = 257
    private let xpc: RemoteXpcClient

    public init(stream: ByteStream) async throws { xpc = try await .opened(stream) }

    /// All fingers that are down, and once more each one that is lifted now.
    public func sendMultitouch(_ contacts: [TouchscreenContact]) async throws {
        // Any clock will do that runs forward.
        try await sendMultitouch(contacts, timestamp: clock_gettime_nsec_np(CLOCK_REALTIME))
    }

    func sendMultitouch(_ contacts: [TouchscreenContact], timestamp: UInt64) async throws {
        let report = try buildMultitouchReport(contacts, timestamp: timestamp)
        try await xpc.sendObject([
            "featureIdentifier": "com.apple.coredevice.feature.remote.universalhidservice",
            "messageType": "Request",
            "payload": ["send": ["_0": .data(report), "_1": .uint64(Self.mainTouchscreen)]],
        ], expectReply: false)
    }
}

/// 58 bytes: `[09, number of contacts, 05]`, five places for `[state, x, y]`, zeros, and at 40 `[02 00 00 00]` and the time in 48
/// bits. Numbers have their little end first.
func buildMultitouchReport(_ contacts: [TouchscreenContact], timestamp: UInt64) throws -> Data {
    let most = 5
    guard contacts.count <= most else { throw Failure("touchscreen report has \(contacts.count) contacts; at most \(most) are supported") }
    var report = Data(count: 58)
    report.replaceSubrange(0..<3, with: [0x09, UInt8(contacts.count), UInt8(most)])
    var seen: Set<UInt8> = []
    for (slot, contact) in contacts.enumerated() {
        guard contact.identity < most else { throw Failure("touchscreen contact identity \(contact.identity) is outside 0..\(most)") }
        guard seen.insert(contact.identity).inserted else { throw Failure("touchscreen contact identity \(contact.identity) is duplicated") }
        let at = 3 + slot * 5
        report[at] = (contact.touching ? 0xC0 : 0) | contact.identity
        report.replaceSubrange(at + 1..<at + 5, with: little(contact.x) + little(contact.y))
    }
    report[40] = 2
    report.replaceSubrange(44..<50, with: little(timestamp).prefix(6))
    return report
}

private func little<T: FixedWidthInteger>(_ value: T) -> [UInt8] { withUnsafeBytes(of: value.littleEndian, Array.init) }
