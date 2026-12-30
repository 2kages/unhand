import Foundation

/// Two ends in this process: what is written at one is read at the other. For tests, and for layers that hand bytes on.
public final class Pipe: ByteStream, @unchecked Sendable {
    private let lock = NSLock()
    private var held = Data()
    private var isClosed = false
    private var waiting: CheckedContinuation<Void, Never>?
    private weak var other: Pipe?
    private var kept: Pipe? // one end holds the other until it is closed

    private init() {}

    public static func pair() -> (Pipe, Pipe) {
        let (a, b) = (Pipe(), Pipe())
        (a.other, b.other, a.kept) = (b, a, b)
        return (a, b)
    }

    public func read(upTo max: Int) async throws -> Data {
        while true {
            try Task.checkCancellation()
            let got: Data? = lock.withLock {
                if !held.isEmpty {
                    let part = held.prefix(max)
                    held = Data(held.dropFirst(part.count))
                    return Data(part)
                }
                return isClosed ? Data() : nil
            }
            if let got { return got }
            await withTaskCancellationHandler {
                await withCheckedContinuation { (told: CheckedContinuation<Void, Never>) in
                    let now = lock.withLock { () -> Bool in
                        if !held.isEmpty || isClosed || Task.isCancelled { return true }
                        waiting = told
                        return false
                    }
                    if now { told.resume() }
                }
            } onCancel: { wake() }
        }
    }

    public func write(_ data: Data) async throws {
        guard let other, !lock.withLock({ isClosed }) else { throw Failure("closed") }
        other.lock.withLock { other.held.append(data) }
        other.wake()
    }

    public func close() {
        let peer = lock.withLock { () -> Pipe? in
            guard !isClosed else { return nil }
            isClosed = true
            defer { kept = nil }
            return other
        }
        wake()
        peer?.close()
    }

    private func wake() {
        lock.withLock { () -> CheckedContinuation<Void, Never>? in defer { waiting = nil }; return waiting }?.resume()
    }
}
