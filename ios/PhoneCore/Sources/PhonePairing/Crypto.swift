import CryptoKit
import Foundation
import PhoneBytes

// What pairing and tunnel both need, in the words of their protocols.

extension Data {
    /// From the system's generator for keys.
    static func random(_ count: Int) -> Data {
        var bytes = Data(count: count)
        bytes.withUnsafeMutableBytes { arc4random_buf($0.baseAddress, count) }
        return bytes
    }

    init<T: FixedWidthInteger>(bigEndian number: T) {
        self = Swift.withUnsafeBytes(of: number.bigEndian) { Data($0) }
    }

    init<T: FixedWidthInteger>(littleEndian number: T) {
        self = Swift.withUnsafeBytes(of: number.littleEndian) { Data($0) }
    }

    /// Takes as long when the first byte differs as when the last does, so that nobody can guess byte by byte.
    func isSame(as other: Data) -> Bool {
        count == other.count && zip(self, other).reduce(0) { $0 | ($1.0 ^ $1.1) } == 0
    }
}

/// HKDF with SHA-512, to a key of 32 bytes.
func hkdf(_ key: Data, salt: String = "", info: String) -> SymmetricKey {
    HKDF<SHA512>.deriveKey(inputKeyMaterial: SymmetricKey(data: key), salt: Data(salt.utf8), info: Data(info.utf8), outputByteCount: 32)
}

/// ChaCha20-Poly1305 with the seal of 16 bytes at the end. `nonce`: 12 bytes.
func chachaSeal(_ plain: Data, _ key: SymmetricKey, nonce: Data) throws -> Data {
    guard let box = try? ChaChaPoly.seal(plain, using: key, nonce: ChaChaPoly.Nonce(data: nonce)) else { throw RemotePairingError.chachaEncryption }
    return box.ciphertext + box.tag
}

func chachaOpen(_ sealed: Data, _ key: SymmetricKey, nonce: Data) throws -> Data {
    guard sealed.count >= 16, let plain = try? ChaChaPoly.open(
        ChaChaPoly.SealedBox(nonce: ChaChaPoly.Nonce(data: nonce), ciphertext: sealed.dropLast(16), tag: sealed.suffix(16)), using: key)
    else { throw RemotePairingError.chachaEncryption }
    return plain
}

/// The nonce of a step of pairing, such as "PS-Msg05".
func stepNonce(_ name: String) -> Data { Data(count: 4) + Data(name.utf8) }

/// JSON as the Rust code writes it: names in order, "/" as it is.
func json(_ object: [String: Any]) throws -> Data {
    try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])
}

/// What is in dictionaries within dictionaries under these names.
func dig(_ value: Any?, _ path: String...) -> Any? {
    path.reduce(value) { ($0 as? [String: Any])?[$1] }
}
