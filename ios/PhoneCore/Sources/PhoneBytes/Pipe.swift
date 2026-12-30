import Foundation

/// Two ends in this process: what is written at one is read at the other. For tests, and for layers that hand bytes on.
public final class Pipe: ByteStream, @unchecked Sendable {
    private let lock = NSLock()
    private var held = Data()
    /// How much of `held` was read already.
    private var done = 0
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
                if done < held.count {
                    let part = held.subdata(in: done..<min(done + max, held.count))
                    done += part.count
                    // What was read is dropped now and then, not at every read: a full pipe read in small parts stays quick.
                    if done == held.count { (held, done) = (Data(), 0) } else if done > 1 << 20 { (held, done) = (held.subdata(in: done..<held.count), 0) }
                    return part
                }
                return isClosed ? Data() : nil
            }
            if let got { return got }
            await withTaskCancellationHandler {
                await withCheckedContinuation { (told: CheckedContinuation<Void, Never>) in
                    let now = lock.withLock { () -> Bool in
                        if done < held.count || isClosed || Task.isCancelled { return true }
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
