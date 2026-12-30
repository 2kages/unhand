#if os(macOS)
import Foundation
import PhoneBytes
import Testing
@testable import PhonePairing

// Against the Rust code that was ported, over a local socket. Set RUST_PEER to the program that
// ios/core/examples/vectors_pairing builds. OPENSSL: an OpenSSL that knows PSK, as a server that nobody here wrote.
private let rust = ProcessInfo.processInfo.environment["RUST_PEER"]
private let openssl = ProcessInfo.processInfo.environment["OPENSSL"]

private final class Program: @unchecked Sendable {
    private let process = Process()
    private let output = Foundation.Pipe()
    private let input = Foundation.Pipe()
    private var lines: AsyncLineSequence<FileHandle.AsyncBytes>.AsyncIterator

    init(_ path: String, _ arguments: [String]) throws {
        lines = output.fileHandleForReading.bytes.lines.makeAsyncIterator()
        (process.executableURL, process.arguments) = (URL(fileURLWithPath: path), arguments)
        (process.standardOutput, process.standardInput, process.standardError) = (output, input, FileHandle.nullDevice)
        try process.run()
    }

    func line() async throws -> String {
        guard let line = try await lines.next() else { throw Failure("no more lines") }
        return line
    }

    func answer() async throws -> [String: Any] { try await JSONSerialization.jsonObject(with: Data(line().utf8)) as? [String: Any] ?? [:] }

    func end() { process.terminate() }
}

/// The test phone does with the Rust host what it does with ours, so it is a fair stand-in for a phone.
@Test(.enabled(if: rust != nil), .timeLimit(.minutes(1)))
func phonePairsWithTheRustHost() async throws {
    let program = try Program(rust!, ["host"])
    defer { program.end() }
    let stream = try await Socket.connect(host: "127.0.0.1", port: UInt16(program.line())!)
    let (host, _, publicKey) = try await Phone().pair(stream)
    let answer = try await program.answer()
    #expect(answer["peer"] as? String == "Test phone")
    #expect(host.name == "Rust host")
    let file = try RpPairingFile.fromBytes(Data((answer["file"] as! String).utf8))
    #expect(file.identifier == host.accountId)
    #expect(file.publicKey == publicKey)
    #expect(file.altIrk == Data(repeating: 0xAB, count: 16))
}

/// The Rust caller is let in with a record that Swift wrote, and its tunnel ends in Swift.
@Test(.enabled(if: rust != nil), .timeLimit(.minutes(1)), arguments: CipherSuite.allCases)
func rustClientIsLetInAndOpensTheTunnel(suite: CipherSuite) async throws {
    let file = RpPairingFile.generate("Unhand")
    let path = FileManager.default.temporaryDirectory.appending(path: "pairing-\(UUID()).plist")
    try file.toBytes().write(to: path)
    defer { try? FileManager.default.removeItem(at: path) }
    let (door, tunnel) = try (Listener(), Listener())
    let program = try Program(rust!, ["client", "\(door.port)", path.path])
    defer { program.end() }
    let first = try await door.accept().0
    let key = try await Phone().answer(first, known: file, port: tunnel.port)
    let packets = try await Phone().answerTunnel(tunnel.accept().0, key: key, suite: suite)
    let echo = Task { while case let part = try await packets.read(upTo: 5000), !part.isEmpty { try await packets.write(part) } }
    let answer = try await program.answer()
    #expect(answer as NSDictionary == ["client": "fd00::2", "server": "fd00::1", "mtu": 1280, "rsd": 58783, "same": true] as NSDictionary)
    echo.cancel()
    first.close()
}

@Test(.enabled(if: rust != nil), .timeLimit(.minutes(1)))
func rustClientIsToldThatItIsNotKnown() async throws {
    let path = FileManager.default.temporaryDirectory.appending(path: "pairing-\(UUID()).plist")
    try RpPairingFile.generate("Unhand").toBytes().write(to: path)
    defer { try? FileManager.default.removeItem(at: path) }
    let door = try Listener()
    let program = try Program(rust!, ["client", "\(door.port)", path.path])
    defer { program.end() }
    let stream = try await door.accept().0
    await #expect(throws: RemotePairingError.pairVerifyFailed) { _ = try await Phone().answer(stream, known: .generate("Unhand"), port: 1) }
    #expect(try await program.answer()["error"] as? String == "Pair verify failed")
}

/// `idevice` as a caller leaves out its UDID, which `idevice` as a host insists on. So this ends after the fifth message of
/// six, when both sides have proved that they have the same key and ours has opened what the Rust side sealed with it.
@Test(.enabled(if: rust != nil), .timeLimit(.minutes(1)))
func rustCallerPairsWithOurHostAsFarAsItCan() async throws {
    let door = try Listener()
    let program = try Program(rust!, ["pair", "\(door.port)"])
    defer { program.end() }
    var info = PairableHostInfo.generate("Unhand", "Mac17,7")
    info.allowsPinlessPairing = true
    var file = RpPairingFile.generate("Unhand")
    let stream = try await door.accept().0
    do { try await PairableHost(.newDevice(stream), info).accept(&file); Issue.record("paired") } catch {
        #expect("\(error)" == "missing string field `remotepairing_udid` in peer device info")
    }
    stream.close()
}

@Test(.enabled(if: openssl != nil), .timeLimit(.minutes(1)), arguments: ["PSK-AES256-CBC-SHA384", "PSK-AES128-CBC-SHA"])
func tlsWithOpenSSL(cipher: String) async throws {
    let key = Data(repeating: 0x5C, count: 32)
    let free = try Listener()
    let port = free.port
    free.close()
    let server = try Program(openssl!, ["s_server", "-accept", "127.0.0.1:\(port)", "-nocert", "-tls1_2", "-cipher", "\(cipher):@SECLEVEL=0", "-rev",
                                        "-psk", String(repeating: "5c", count: 32), "-psk_hint", "hint"])
    defer { server.end() }
    var stream: Socket?
    for _ in 0..<50 where stream == nil {
        try await Task.sleep(for: .milliseconds(100))
        stream = try? await Socket.connect(host: "127.0.0.1", port: port)
    }
    let tls = try await TlsPskStream.handshake(#require(stream), psk: key)
    // It sends each line back the other way round.
    for text in ["hello", String(repeating: "ab", count: 4000), "again"] {
        try await tls.write(Data("\(text)\n".utf8))
        #expect(try await String(decoding: tls.read(exactly: text.count + 1), as: UTF8.self) == "\(String(text.reversed()))\n")
    }
    tls.close()
}
#endif
