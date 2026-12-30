import Foundation
import PhoneBytes

/// A property list's dictionary.
typealias Dictionary = [String: Any]

// `as? Bool` and `as? UInt64` turn one into the other; Apple refuses a request in which they are mixed up.

func boolean(_ value: Any?) -> Bool? {
    guard let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else { return nil }
    return number.boolValue
}

func unsigned(_ value: Any?) -> UInt64? {
    guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(), !CFNumberIsFloatType(number),
          number.compare(0) != .orderedAscending else { return nil }
    return number.uint64Value
}

func dictionary(_ data: Data) throws -> Dictionary {
    guard let list = try PropertyListSerialization.propertyList(from: data, format: nil) as? Dictionary else { throw Failure("not a dictionary") }
    return list
}
