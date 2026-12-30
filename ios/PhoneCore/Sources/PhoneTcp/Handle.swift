// Ported from jktcp 0.1.8, src/handle.rs, Copyright (c) 2026 Jackson Coxson, MIT (ios/licenses/jktcp-MIT.txt).
// There, one task does everything in turn; here one reads the tunnel, one writes to it and one keeps the time, so a call
// that nobody answers does not hold up the other connections.
import Foundation
import PhoneBytes

/// One task that sleeps until it is woken. Everything here happens under the engine's lock.
final class Waiter {
    private var told: CheckedContinuation<Void, Never>?
    private var woken = false

    func clear() { woken = false }

    func wake() {
        guard let told else { return woken = true }
        self.told = nil
        told.resume()
    }

    func sleep(_ told: CheckedContinuation<Void, Never>) {
        self.told = told
        if woken { woken = false; wake() }
    }
}

/// The stack at work between a tunnel and the tasks that use its connections.
final class Engine: @unchecked Sendable {
    /// So many packets may wait to be written before no more are read: who answers must also be heard.
    private static let most = 256

    private let lock = NSLock()
    private let tunnel: ByteStream
    private var stack: Stack
    /// Why nothing works any more.
    private var over: Failure?
    private let outgoing = Waiter(), roomy = Waiter(), waiting = Waiter()

    init(_ adapter: Adapter) { (tunnel, stack) = (adapter.tunnel, adapter.stack) }

    /// The tasks hold the engine until it is over.
    func start() {
        Task.detached(priority: .userInitiated) { await self.read() }
        Task.detached(priority: .userInitiated) { await self.write() }
        Task.detached(priority: .userInitiated) { await self.keepTime() }
    }

    /// What `look` finds, as soon as it finds something. It looks under the lock, again each time `waiter` is woken.
    private func wait<T>(_ waiter: Waiter, _ look: () throws -> T?) async throws -> T {
        while true {
            try Task.checkCancellation()
            if let found = try lock.withLock({ waiter.clear(); return try look() }) { return found }
            await withTaskCancellationHandler {
                await withCheckedContinuation { told in lock.withLock { waiter.sleep(told) } }
            } onCancel: {
                lock.withLock { waiter.wake() }
            }
        }
    }

    // MARK: - What a connection asks for

    func connect(_ port: UInt16) async throws -> Connection {
        let connection = try lock.withLock {
            if let over { throw over }
            defer { outgoing.wake() }
            return stack.connect(port, now: .now)
        }
        do {
            try await within("connect", 8) {
                try await self.wait(connection.readable) { () -> Void? in
                    switch connection.status {
                    case .waitingForSyn: return nil
                    case .error(let failure) where !connection.hasConnected: throw Failure("failed to connect: \(failure)")
                    default: return ()
                    }
                }
            }
        } catch {
            // If the other side answers later all the same, it is told that nobody is here any more.
            lock.withLock {
                connection.isAbandoned = true
                stack.tend(now: .now)
                outgoing.wake()
            }
            throw error
        }
        return connection
    }

    func read(_ connection: Connection, _ max: Int) async throws -> Data {
        try await wait(connection.readable) {
            if let part = connection.take(max) {
                stack.hasRead(connection)
                outgoing.wake()
                return part
            }
            switch connection.status {
            case .ended: return Data()
            case .error(let failure): throw failure
            default: return nil
            }
        }
    }

    /// Returns when the tunnel has taken all of it, which the other side's window may hold up.
    func write(_ connection: Connection, _ data: Data) async throws {
        try lock.withLock {
            try check(connection)
            connection.writeBuffer.append(data)
            outgoing.wake()
        }
        try await wait(connection.writable) { () -> Void? in
            try check(connection)
            return connection.writeBuffer.isEmpty && !connection.isSending ? () : nil
        }
    }

    private func check(_ connection: Connection) throws {
        switch connection.status {
        case .error(let failure): throw failure
        case .ended: throw Failure("closed")
        default: break
        }
    }

    func close(_ connection: Connection) {
        lock.withLock {
            stack.close(connection)
            (connection.readBuffer, connection.unread) = (Queue(), 0)
            connection.end(.error(Failure("closed")))
            outgoing.wake()
        }
    }

    /// Ends everything. Goodbyes to connections closed before this still go out, if the tunnel takes them soon.
    func close() {
        guard end(Failure("adapter closed")) else { return }
        Task.detached { [tunnel] in
            try? await Task.sleep(for: .seconds(1))
            tunnel.close()
        }
    }

    // MARK: - The tasks

    @discardableResult
    private func end(_ why: Failure) -> Bool {
        lock.withLock {
            guard over == nil else { return false }
            over = why
            stack.fail(why)
            for waiter in [outgoing, roomy, waiting] { waiter.wake() }
            return true
        }
    }

    private func end(_ error: Error) {
        end(error as? Failure ?? Failure("transport: \(error)"))
        tunnel.close()
    }

    private func read() async {
        var held = Data()
        do {
            while true {
                try await wait(roomy) { () -> Void? in
                    if let over { throw over }
                    return stack.outbox.count < Self.most ? () : nil
                }
                let more = try await tunnel.read(upTo: 65536)
                guard !more.isEmpty else { throw Failure("transport closed") }
                held = held.isEmpty ? more : held + more
                let used = try held.withUnsafeBytes(take)
                held = Data(held.dropFirst(used))
            }
        } catch {
            // Closing it ourselves is no failure of the tunnel; what is left to say is being said.
            if !lock.withLock({ over != nil }) { end(error) }
        }
    }

    /// Hands the whole packets in `bytes` to the stack. How many bytes they were.
    private func take(_ bytes: UnsafeRawBufferPointer) throws -> Int {
        var used = 0
        try lock.withLock {
            defer { outgoing.wake() }
            while over == nil, let (packet, length) = try Ipv6Packet.parse(UnsafeRawBufferPointer(rebasing: bytes[used...])) {
                used += length
                guard packet.nextHeader == Ipv6Packet.tcp else { continue }
                stack.received(try TcpPacket.parse(packet.payload))
                stack.tend(now: .now)
            }
        }
        return used
    }

    private func write() async {
        do {
            while true {
                let (packet, connection) = try await wait(outgoing) { () -> (packet: Data, of: Connection?)? in
                    if let next = stack.next(now: .now) {
                        if stack.needsClock { waiting.wake() }
                        return next
                    }
                    if let over { throw over }
                    return nil
                }
                // One write for each packet, as the tunnel makes one record of each.
                try await tunnel.write(packet)
                lock.withLock {
                    connection?.isSending = false
                    connection?.writable.wake()
                    roomy.wake()
                }
            }
        } catch { end(error) }
    }

    private func keepTime() async {
        while true {
            do {
                try await wait(waiting) { () -> Void? in
                    if let over { throw over }
                    return stack.needsClock ? () : nil
                }
                try await Task.sleep(for: .milliseconds(250), clock: .suspending)
            } catch { return }
            lock.withLock {
                stack.tend(now: .now, patience: .milliseconds(500))
                outgoing.wake()
            }
        }
    }
}

/// The way to the ports at the other end of the tunnel. The tunnel is closed when this is let go and no stream made by it
/// is left, or by `close()`.
public final class AdapterHandle: Dialer {
    let engine: Engine

    init(_ adapter: Adapter) {
        engine = Engine(adapter)
        engine.start()
    }

    deinit { engine.close() }

    /// Gives up after 8 seconds.
    public func connect(port: UInt16) async throws -> ByteStream {
        StreamHandle(self, try await engine.connect(port))
    }

    /// Ends the tunnel and every stream in it.
    public func close() { engine.close() }
}

/// One connection. Closed when it is let go.
final class StreamHandle: ByteStream, @unchecked Sendable {
    private let adapter: AdapterHandle
    private let connection: Connection

    init(_ adapter: AdapterHandle, _ connection: Connection) { (self.adapter, self.connection) = (adapter, connection) }

    deinit { close() }

    func read(upTo max: Int) async throws -> Data { try await adapter.engine.read(connection, max) }
    func write(_ data: Data) async throws { try await adapter.engine.write(connection, data) }
    func close() { adapter.engine.close(connection) }
}
