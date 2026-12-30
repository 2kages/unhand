// Ported from idevice 0.1.69, src/remote_pairing/tls_psk.rs, Copyright (c) 2026 Jackson Coxson, MIT (ios/licenses/idevice-MIT.txt).
import Foundation
import PhoneBytes

enum RecordType {
    static let changeCipherSpec: UInt8 = 20, alert: UInt8 = 21, handshake: UInt8 = 22, applicationData: UInt8 = 23
}

enum HandshakeType {
    static let clientHello: UInt8 = 1, serverHello: UInt8 = 2, serverHelloDone: UInt8 = 14, clientKeyExchange: UInt8 = 16, finished: UInt8 = 20
}

/// TLS 1.2 with a key that both sides have, without certificates: no more of it than the phone's tunnel needs.
/// Network.framework can do it as well, but only over a connection that it opened itself.
final class TlsPskStream: ByteStream, @unchecked Sendable {
    private static let maxPlaintext = 16384

    private let records: RecordReader
    private let inner: ByteStream
    private var writer: RecordCipher // only `write` uses it
    private var reader: RecordCipher // only `read` uses it, and what follows
    private var opened = Data()
    private var hasEnded = false

    init(_ records: RecordReader, writer: RecordCipher, reader: RecordCipher) {
        (self.records, inner, self.writer, self.reader) = (records, records.inner, writer, reader)
    }

    static func handshake(_ stream: ByteStream, psk: Data) async throws -> TlsPskStream {
        let records = RecordReader(stream)
        func send(_ type: UInt8, _ body: Data) async throws { try await stream.write(record(type, body)) }
        func receive() async throws -> (type: UInt8, body: Data) {
            guard let next = try await records.next() else { throw Failure("closed during the TLS handshake") }
            if next.type == RecordType.alert { throw Failure("TLS Alert: level=\(next.body.first ?? 0) desc=\(next.body.dropFirst().first ?? 0)") }
            return next
        }

        let clientRandom = Data.random(32)
        let suites = CipherSuite.allCases.reduce(into: Data()) { $0 += Data(bigEndian: $1.rawValue) }
        // Version, random, no session, the suites, no compression.
        let hello = message(HandshakeType.clientHello, Data([3, 3]) + clientRandom + [0] + Data(bigEndian: UInt16(suites.count)) + suites + [1, 0])
        var transcript = hello
        try await send(RecordType.handshake, hello)

        // The server may put its messages into one record or into several.
        var unread = Data()
        var serverHello: Data?
        var isDone = false
        while !isDone {
            let (type, body) = try await receive()
            guard type == RecordType.handshake else { throw Failure("Expected handshake, got ct=\(type)") }
            transcript += body
            unread += body
            while let (type, body) = takeMessage(&unread) {
                if type == HandshakeType.serverHello { serverHello = body }
                if type == HandshakeType.serverHelloDone { isDone = true }
            }
        }
        // Version, random, the session's length and name, the suite.
        guard let serverHello, serverHello.count >= 35, case let rest = serverHello.dropFirst(35 + Int(serverHello[34])).prefix(2), rest.count == 2 else {
            throw Failure("no TLS ServerHello")
        }
        let selected = rest.reduce(0) { $0 << 8 | UInt16($1) }
        guard let suite = CipherSuite(rawValue: selected) else { throw Failure("Server selected unsupported cipher: \(String(selected, radix: 16))") }
        let keys = TlsKeys(suite, psk: psk, clientRandom: clientRandom, serverRandom: serverHello.subdata(in: 2..<34))
        var (writer, reader) = (keys.client, keys.server)

        let exchange = message(HandshakeType.clientKeyExchange, Data([0, 0])) // the key has no name
        transcript += exchange
        try await send(RecordType.handshake, exchange)
        try await send(RecordType.changeCipherSpec, Data([1]))
        let finished = message(HandshakeType.finished, keys.finished("client", transcript))
        try await send(RecordType.handshake, writer.seal(RecordType.handshake, finished))

        while true {
            let (type, body) = try await receive()
            // What the server's Finished says is not checked, as in the Rust code: that it opens shows that the server has the key.
            if type == RecordType.handshake, try reader.open(type, body).first == HandshakeType.finished { break }
        }
        return TlsPskStream(records, writer: writer, reader: reader)
    }

    func read(upTo max: Int) async throws -> Data {
        while opened.isEmpty {
            guard !hasEnded, let (type, body) = try await records.next() else { return Data() }
            let plain = try reader.open(type, body)
            switch type {
            case RecordType.applicationData: opened = plain
            case RecordType.alert where plain.last == 0: hasEnded = true // close_notify
            case RecordType.alert: throw Failure("TLS Alert: level=\(plain.first ?? 0) desc=\(plain.last ?? 0)")
            default: throw Failure("Expected application data, got ct=\(type)")
            }
        }
        let part = Data(opened.prefix(max))
        opened = opened.dropFirst(part.count)
        return part
    }

    func write(_ data: Data) async throws {
        var rest = data[...]
        while !rest.isEmpty {
            let sealed = try writer.seal(RecordType.applicationData, Data(rest.prefix(Self.maxPlaintext)))
            rest = rest.dropFirst(Self.maxPlaintext)
            try await inner.write(Self.record(RecordType.applicationData, sealed))
        }
    }

    func close() { inner.close() }

    static func record(_ type: UInt8, _ body: Data) -> Data { Data([type, 3, 3]) + Data(bigEndian: UInt16(body.count)) + body }

    static func message(_ type: UInt8, _ body: Data) -> Data { Data([type]) + Data(bigEndian: UInt32(body.count)).dropFirst() + body }

    /// The first whole handshake message, without its header.
    static func takeMessage(_ bytes: inout Data) -> (type: UInt8, body: Data)? {
        guard bytes.count >= 4 else { return nil }
        let count = bytes.dropFirst().prefix(3).reduce(0) { $0 << 8 | Int($1) }
        guard bytes.count >= 4 + count else { return nil }
        defer { bytes = Data(bytes.dropFirst(4 + count)) }
        return (bytes.first!, Data(bytes.dropFirst(4).prefix(count)))
    }
}

/// Cuts what comes in into records. Keeps the start of one if a `next` is cancelled, so that the following one goes on with it.
final class RecordReader: @unchecked Sendable {
    let inner: ByteStream
    private var held = Data()

    init(_ inner: ByteStream) { self.inner = inner }

    /// Nil when the other side has ended the connection.
    func next() async throws -> (type: UInt8, body: Data)? {
        while true {
            if held.count >= 5 {
                let end = 5 + (Int(held[3]) << 8 | Int(held[4]))
                if held.count >= end {
                    defer { held = Data(held.dropFirst(end)) }
                    return (held[0], held.subdata(in: 5..<end))
                }
            }
            let more = try await inner.read(upTo: 16384)
            if more.isEmpty { return nil }
            held += more
        }
    }
}
