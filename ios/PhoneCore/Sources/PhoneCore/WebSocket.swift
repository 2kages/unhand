import Foundation
import Network
import PhoneBytes

/// A WebSocket opened by this side, for text.
final class WebSocket: @unchecked Sendable {
    enum Heard {
        case text(String)
        /// The connection is over, and why.
        case end(String)
    }

    private let connection: NWConnection
    /// Rings when something has come.
    private let bell: Bell
    private let lock = NSLock()
    private var heard: Heard?

    /// `bell` rings whenever `take` has something new.
    static func connect(_ address: String, headers: [(String, String)], within seconds: Double, bell: Bell) async throws -> WebSocket {
        guard let url = URL(string: address), let scheme = url.scheme, ["ws", "wss"].contains(scheme), url.host() != nil else { throw Failure("bad address") }
        let socket = NWProtocolWebSocket.Options()
        socket.setAdditionalHeaders(headers.map { (name: $0.0, value: $0.1) })
        socket.autoReplyPing = true
        socket.maximumMessageSize = 1 << 20
        let way: NWParameters = scheme == "wss" ? .tls : .tcp
        way.defaultProtocolStack.applicationProtocols.insert(socket, at: 0)
        let new = WebSocket(NWConnection(to: .url(url), using: way), bell)
        do { try await new.open(seconds) } catch {
            new.drop()
            throw error
        }
        new.listen()
        return new
    }

    private init(_ connection: NWConnection, _ bell: Bell) { (self.connection, self.bell) = (connection, bell) }

    deinit { connection.cancel() }

    private func open(_ seconds: Double) async throws {
        try await limited("no answer", seconds) { [self] in
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (told: CheckedContinuation<Void, Error>) in
                    // Told once: only the first of these counts.
                    let first = Once(told)
                    connection.stateUpdateHandler = { state in
                        switch state {
                        case .ready: first.tell(.success(()))
                        // It would try again by itself. How often is decided in `Line`.
                        case .waiting(let why), .failed(let why): first.tell(.failure(Failure("\(why)")))
                        case .cancelled: first.tell(.failure(Failure("closed")))
                        default: break
                        }
                    }
                    connection.start(queue: .global(qos: .userInitiated))
                }
            } onCancel: { connection.forceCancel() }
        }
    }

    /// Asks for one message. The next one only once this one was taken: what nobody takes stays with the sender.
    private func listen() {
        connection.receiveMessage { [weak self] data, context, _, error in
            guard let self else { return }
            let kind = (context?.protocolMetadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata)?.opcode
            switch kind {
            case .text: tell(.text(String(decoding: data ?? Data(), as: UTF8.self)))
            case .binary, .ping, .pong, .cont: listen()
            default: tell(.end(error.map { "\($0)" } ?? "closed"))
            }
        }
    }

    private func tell(_ what: Heard) {
        lock.withLock { heard = what }
        bell.ring()
    }

    /// What has come, once.
    func take() -> Heard? {
        let now = lock.withLock { () -> Heard? in
            defer { heard = nil }
            return heard
        }
        if case .text = now { listen() }
        return now
    }

    func send(_ text: String, within seconds: Double) async throws {
        try await send(Data(text.utf8), .init(opcode: .text), seconds)
    }

    private func send(_ data: Data?, _ kind: NWProtocolWebSocket.Metadata, _ seconds: Double) async throws {
        try await limited("too slow", seconds) { [connection] in
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (told: CheckedContinuation<Void, Error>) in
                    connection.send(content: data, contentContext: .init(identifier: "message", metadata: [kind]), completion: .contentProcessed { why in
                        told.resume(with: why.map { .failure($0) } ?? .success(()))
                    })
                }
            } onCancel: { connection.forceCancel() }
        }
    }

    /// Says goodbye, and waits a moment for the other side to have heard it: the process may end right after this, and with it
    /// whatever is still on its way.
    func close(code: UInt16) async {
        let goodbye = NWProtocolWebSocket.Metadata(opcode: .close)
        goodbye.closeCode = .applicationCode(code)
        let end = Bell.Moment.now + .milliseconds(700)
        if (try? await send(nil, goodbye, 0.5)) != nil {
            while Bell.Moment.now < end {
                if case .end = take() { break }
                await bell.wait(until: end)
            }
        }
        drop()
    }

    func drop() { connection.cancel() }
}

/// As `within`, but what it says when the time is over is `why` alone.
private func limited(_ why: String, _ seconds: Double, _ work: @escaping @Sendable () async throws -> Void) async throws {
    try await withThrowingTaskGroup(of: Void.self) { group in
        group.addTask(operation: work)
        group.addTask {
            try await Task.sleep(for: .seconds(seconds))
            throw Failure(why)
        }
        defer { group.cancelAll() }
        try await group.next()
    }
}

private final class Once: @unchecked Sendable {
    private let lock = NSLock()
    private var told: CheckedContinuation<Void, Error>?

    init(_ told: CheckedContinuation<Void, Error>) { self.told = told }

    func tell(_ result: Result<Void, Error>) {
        lock.withLock { () -> CheckedContinuation<Void, Error>? in
            defer { told = nil }
            return told
        }?.resume(with: result)
    }
}
