import Foundation
import Security

/// What lets into this phone. It lies in the Keychain, for the app and its tunnel only, and goes into no backup.
///
/// How `load` and `save` use the Keychain is adapted from Freefall, ios/App/Alone.swift, Copyright (c) 2026 Senol Dogan, MIT
/// (licenses/Freefall-MIT.txt).
struct Secrets: Codable {
    private(set) var id = random(10)
    private(set) var secret = random(40)
    private(set) var key = random(16)
    /// Made by pairing the phone with itself.
    var pairing: Data?
    /// What opens this phone, if its owner lets AIs do that. It goes to the core in the tunnel and nowhere else.
    var passcode: String?

    /// What the owner gives to an AI. Whoever has it can use the phone.
    var address: String { "https://\(Shared.relayHost)/mcp/\(id)\(key)" }

    /// For an AI that signs in (`../../docs/protocol.md`): no key in it, the owner says yes in the app.
    var signInAddress: String { "https://\(Shared.relayHost)/mcp/\(id)" }

    /// For the core.
    var account: [String: Any] {
        ["relay": "wss://\(Shared.relayHost)", "id": id, "secret": secret, "key": key, "version": Self.version]
    }

    /// What the relay is told about this app, as "1.0+261230.2010".
    private static let version = ["CFBundleShortVersionString", "CFBundleVersion"]
        .compactMap { Bundle.main.object(forInfoDictionaryKey: $0) as? String }.joined(separator: "+")

    mutating func changeAddress() { key = Self.random(16) }

    private static func random(_ length: Int) -> String {
        String((0..<length).map { _ in "abcdefghijklmnopqrstuvwxyz0123456789".randomElement()! })
    }

    // MARK: Keychain

    /// The name of the service is the app's former one: under another, an installed app would lose its pairing and its address.
    private static let place: [CFString: Any] = [
        kSecClass: kSecClassGenericPassword, kSecAttrService: "PhoneConnector", kSecAttrAccount: "secrets", kSecAttrAccessGroup: Shared.group,
    ]

    static func load() -> Secrets? {
        var found: CFTypeRef?
        guard SecItemCopyMatching(place.merging([kSecReturnData: true]) { $1 } as CFDictionary, &found) == errSecSuccess else { return nil }
        guard var secrets = (found as? Data).flatMap({ try? JSONDecoder().decode(Secrets.self, from: $0) }) else { return nil }
        // Addresses were longer once. An app from then keeps its pairing, and its address is the start of the old one.
        if secrets.id.count > 10 { (secrets.id, secrets.key) = (String(secrets.id.prefix(10)), String(secrets.key.prefix(16))) }
        return secrets
    }

    func save() throws {
        // The tunnel starts by itself after a restart, and has to read this while the phone is locked.
        let new: [CFString: Any] = [kSecValueData: try JSONEncoder().encode(self), kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        var status = SecItemUpdate(Self.place as CFDictionary, new as CFDictionary)
        if status == errSecItemNotFound { status = SecItemAdd(Self.place.merging(new) { $1 } as CFDictionary, nil) }
        guard status == errSecSuccess else { throw Core.Failure(why: "Keychain \(status)") }
    }
}
