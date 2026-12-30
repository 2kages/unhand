import CryptoKit
import Foundation

/// A JSON value as it came in. Asked for what it is not, it answers nil.
struct JSON: @unchecked Sendable {
    let value: Any?

    init(_ value: Any?) { self.value = value }

    init(reading data: Data) throws { value = try JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed) }

    subscript(key: String) -> JSON { JSON((value as? [String: Any])?[key]) }

    var object: [String: Any]? { value as? [String: Any] }
    var string: String? { value as? String }
    var bool: Bool? { number.flatMap { Self.isBool($0) ? $0.boolValue : nil } }
    var double: Double? { number.flatMap { Self.isBool($0) ? nil : $0.doubleValue } }
    /// A whole number that is not below zero.
    var uint: UInt64? { number.flatMap { Self.isBool($0) || CFNumberIsFloatType($0) ? nil : UInt64(exactly: $0) } }

    private var number: NSNumber? { value as? NSNumber }
    private static func isBool(_ number: NSNumber) -> Bool { CFGetTypeID(number) == CFBooleanGetTypeID() }
}

/// As JSON on one line, always in the same order.
func written(_ value: [String: Any]) -> String {
    let data = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .withoutEscapingSlashes])
    return data.map { String(decoding: $0, as: UTF8.self) } ?? "{}"
}

/// SHA-256 in hex digits.
func sha(_ text: String) -> String { hex(SHA256.hash(data: Data(text.utf8))) }

func hex(_ bytes: some Sequence<UInt8>) -> String { bytes.map { String(format: "%02x", $0) }.joined() }
