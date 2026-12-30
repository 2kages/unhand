// Ported from idevice 0.1.69, src/services/core_device/pasteboard_service.rs, Copyright (c) 2026 Jackson Coxson, MIT
// (ios/licenses/idevice-MIT.txt).
import Foundation
import PhoneBytes
import PhoneXPC
import struct PhoneXPC.XPCDictionary

/// What was copied last.
public struct PasteboardServiceClient: RsdService {
    public static let rsdServiceName = "com.apple.coredevice.pasteboardservice"
    /// The kinds under which a text may lie there, the most exact first.
    private static let texts = ["public.utf8-plain-text", "public.plain-text", "public.text"]
    private let xpc: RemoteXpcClient

    public init(stream: ByteStream) async throws { xpc = try await .opened(stream) }

    /// The text there, if it is one. Of anything larger than `threshold` bytes the phone tells only the size
    /// (`get_with_policy(…, Threshold(…))` and `text()` in the Rust code).
    public func getText(threshold: Int64) async throws -> String? {
        try await xpc.sendObject(["command": "PULL", "pasteboardName": "general", "dataPolicy": ["thresholdData": ["bytes": .int64(threshold)]]], expectReply: true)
        let answer = try await xpc.recv()
        guard answer.asDictionary != nil else { throw malformed("(root)") }
        let board = answer["pasteboard"]?.asDictionary.map(XPCObject.dictionary) ?? answer
        for item in board["items"]?.asArray ?? [] {
            for kind in Self.texts {
                if let bytes = item["data"]?[kind]?["data"]?.asData, let text = String(validating: bytes, as: UTF8.self) { return text }
            }
        }
        return nil
    }

    /// Puts a text there instead of what there was.
    public func setText(_ text: String) async throws {
        let bytes: XPCObject = ["data": .data(Data(text.utf8))]
        var data: XPCDictionary = [:]
        for kind in Self.texts { data[kind] = bytes }
        try await xpc.sendObject([
            "command": "SET",
            "pasteboardName": "general",
            "items": [["types": .array(Self.texts.map { .string($0) }), "data": .dictionary(data)]],
            "sourceMetadata": .null,
        ], expectReply: true)
        _ = try await xpc.recv()
    }
}
