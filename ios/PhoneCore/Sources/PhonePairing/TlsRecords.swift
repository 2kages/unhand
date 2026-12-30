// Ported from idevice 0.1.69, src/remote_pairing/tls_psk.rs, Copyright (c) 2026 Jackson Coxson, MIT (ios/licenses/idevice-MIT.txt).
import CommonCrypto // AES-CBC, which CryptoKit does not have
import CryptoKit
import Foundation
import PhoneBytes

/// The two ways of TLS 1.2 to secure a connection with nothing but a shared key that we offer. iOS takes the first.
enum CipherSuite: UInt16, CaseIterable {
    case aes256CbcSha384 = 0x00AF
    case aes128CbcSha = 0x008C

    var keyLength: Int { self == .aes256CbcSha384 ? 32 : 16 }
    var macLength: Int { self == .aes256CbcSha384 ? 48 : 20 }

    /// Seals a record.
    func mac(_ key: Data, _ data: Data) -> Data {
        let key = SymmetricKey(data: key)
        return self == .aes256CbcSha384 ? Data(HMAC<SHA384>.authenticationCode(for: data, using: key))
            : Data(HMAC<Insecure.SHA1>.authenticationCode(for: data, using: key))
    }

    func hash(_ data: Data) -> Data {
        self == .aes256CbcSha384 ? Data(SHA384.hash(data: data)) : Data(SHA256.hash(data: data))
    }

    /// Makes many bytes out of a secret: the PRF of RFC 5246, section 5.
    func expand(_ secret: Data, _ label: String, _ seed: Data, _ count: Int) -> Data {
        let secret = SymmetricKey(data: secret)
        func hmac(_ data: Data) -> Data {
            self == .aes256CbcSha384 ? Data(HMAC<SHA384>.authenticationCode(for: data, using: secret))
                : Data(HMAC<SHA256>.authenticationCode(for: data, using: secret))
        }
        let seed = Data(label.utf8) + seed
        var (a, out) = (hmac(seed), Data())
        while out.count < count {
            out += hmac(a + seed)
            a = hmac(a)
        }
        return out.prefix(count)
    }
}

/// The keys of a connection, from the key that both sides had before it.
struct TlsKeys {
    let suite: CipherSuite
    let master: Data
    /// For what the client sends, and what the server sends.
    let client, server: RecordCipher

    init(_ suite: CipherSuite, psk: Data, clientRandom: Data, serverRandom: Data) {
        let count = Data(bigEndian: UInt16(psk.count))
        self.suite = suite
        master = suite.expand(count + Data(count: psk.count) + count + psk, "master secret", clientRandom + serverRandom, 48)
        var block = suite.expand(master, "key expansion", serverRandom + clientRandom, 2 * (suite.macLength + suite.keyLength))
        func next(_ count: Int) -> Data {
            defer { block = block.dropFirst(count) }
            return Data(block.prefix(count))
        }
        let macs = (next(suite.macLength), next(suite.macLength))
        client = RecordCipher(suite: suite, macKey: macs.0, key: next(suite.keyLength))
        server = RecordCipher(suite: suite, macKey: macs.1, key: next(suite.keyLength))
    }

    /// By which a side shows that it has seen the same handshake. `who`: "client" or "server".
    func finished(_ who: String, _ transcript: Data) -> Data {
        suite.expand(master, "\(who) finished", suite.hash(transcript), 12)
    }
}

/// Seals or opens the records of one direction, which are counted.
struct RecordCipher {
    let suite: CipherSuite
    let macKey, key: Data
    var sequence: UInt64 = 0

    init(suite: CipherSuite, macKey: Data, key: Data) { (self.suite, self.macKey, self.key) = (suite, macKey, key) }

    /// What goes after the record's header.
    mutating func seal(_ type: UInt8, _ plain: Data, iv: Data = .random(16)) throws -> Data {
        let sealed = plain + mac(type, plain)
        let padding = 16 - sealed.count % 16
        defer { sequence += 1 }
        return try iv + cbc(kCCEncrypt, sealed + Data(repeating: UInt8(padding - 1), count: padding), iv)
    }

    mutating func open(_ type: UInt8, _ body: Data) throws -> Data {
        guard body.count >= 32, body.count % 16 == 0 else { throw Failure("TLS record of \(body.count) bytes") }
        let padded = try cbc(kCCDecrypt, Data(body.dropFirst(16)), Data(body.prefix(16)))
        let count = padded.count - Int(padded.last!) - 1 - suite.macLength
        guard count >= 0 else { throw Failure("Decrypted content too short for MAC") }
        let plain = Data(padded.prefix(count))
        guard mac(type, plain).isSame(as: padded.dropFirst(count).prefix(suite.macLength)) else { throw Failure("TLS MAC verification failed") }
        sequence += 1
        return plain
    }

    private func mac(_ type: UInt8, _ plain: Data) -> Data {
        suite.mac(macKey, Data(bigEndian: sequence) + [type, 3, 3] + Data(bigEndian: UInt16(plain.count)) + plain)
    }

    private func cbc(_ operation: Int, _ input: Data, _ iv: Data) throws -> Data {
        var output = Data(count: input.count)
        var moved = 0
        let status = output.withUnsafeMutableBytes { output in input.withUnsafeBytes { input in iv.withUnsafeBytes { iv in key.withUnsafeBytes { key in
            CCCrypt(CCOperation(operation), CCAlgorithm(kCCAlgorithmAES), 0, key.baseAddress, key.count, iv.baseAddress,
                    input.baseAddress, input.count, output.baseAddress, output.count, &moved)
        } } } }
        guard status == kCCSuccess, moved == input.count else { throw Failure("AES-CBC: \(status)") }
        return output
    }
}
