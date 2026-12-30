import Foundation

/// Wakes the one task that waits for it. If it rang before, that task does not wait at all. Whoever wakes up looks for itself
/// what there is to do.
final class Bell: @unchecked Sendable {
    typealias Moment = SuspendingClock.Instant // this clock stands still while the phone sleeps

    private let lock = NSLock()
    private var hasRung = false
    private var waiting: CheckedContinuation<Void, Never>?

    func ring() {
        lock.withLock { () -> CheckedContinuation<Void, Never>? in
            defer { waiting = nil }
            if waiting == nil { hasRung = true }
            return waiting
        }?.resume()
    }

    /// Until it rings, or until `end`.
    func wait(until end: Moment? = nil) async {
        let alarm = end.map { end in
            Task {
                try await Task.sleep(until: end, tolerance: .milliseconds(5), clock: .suspending)
                ring()
            }
        }
        await withCheckedContinuation { (told: CheckedContinuation<Void, Never>) in
            let mustWait = lock.withLock {
                defer { hasRung = false }
                if !hasRung { waiting = told }
                return !hasRung
            }
            if !mustWait { told.resume() }
        }
        alarm?.cancel()
    }
}
