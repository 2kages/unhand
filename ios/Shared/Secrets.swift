import Foundation
import Security

/// What lets into this phone. It lies in the Keychain, for the app and its tunnel only, and goes into no backup.
struct Secrets: Codable {
    private static let host = "phoneconnector.kiennt.com"

    private(set) var id = random(20)
    private(set) var secret = random(40)
    private(set) var key = random(32)
    /// Made by pairing the phone with itself.
    var pairing: Data?

    /// What the owner gives to an AI. Whoever has it can use the phone.
    var address: String { "https://\(Self.host)/mcp/\(id)\(key)" }

    /// For the core.
    var account: [String: Any] { ["relay": "wss://\(Self.host)", "id": id, "secret": secret, "key": key] }

    mutating func changeAddress() { key = Self.random(32) }

    private static func random(_ length: Int) -> String {
        String((0..<length).map { _ in "abcdefghijklmnopqrstuvwxyz0123456789".randomElement()! })
    }

    // MARK: Keychain

    private static let place: [CFString: Any] = [
        kSecClass: kSecClassGenericPassword, kSecAttrService: "PhoneConnector", kSecAttrAccount: "secrets", kSecAttrAccessGroup: Shared.group,
    ]

    static func load() -> Secrets? {
        var found: CFTypeRef?
        guard SecItemCopyMatching(place.merging([kSecReturnData: true]) { $1 } as CFDictionary, &found) == errSecSuccess else { return nil }
        return (found as? Data).flatMap { try? JSONDecoder().decode(Secrets.self, from: $0) }
    }

    func save() throws {
        // The tunnel starts by itself after a restart, and has to read this while the phone is locked.
        let new: [CFString: Any] = [kSecValueData: try JSONEncoder().encode(self), kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        var status = SecItemUpdate(Self.place as CFDictionary, new as CFDictionary)
        if status == errSecItemNotFound { status = SecItemAdd(Self.place.merging(new) { $1 } as CFDictionary, nil) }
        guard status == errSecSuccess else { throw Core.Failure(why: "Keychain \(status)") }
    }
}
