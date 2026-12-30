import Foundation

typealias Instant = SuspendingClock.Instant

/// State that several tasks share, and that a task can wait on until it is as it needs it.
final class Monitor<State>: @unchecked Sendable {
    private let lock = NSLock()
    private var state: State
    private var changes = 0
    private var sleepers: [CheckedContinuation<Void, Never>] = []

    init(_ state: State) { self.state = state }

    /// Looks at the state or changes it, and has those who wait look again.
    func with<T>(_ body: (inout State) throws -> T) rethrows -> T {
        defer { wake() }
        return try lock.withLock {
            changes += 1
            return try body(&state)
        }
    }

    /// What `take` gives as soon as it gives something; nil when `deadline` comes first. `take` is tried once in any case.
    func wait<T>(until deadline: Instant, _ take: (inout State) throws -> T?) async throws -> T? {
        var timer: Task<Void, Never>?
        defer { timer?.cancel() }
        while true {
            let (taken, seen) = try lock.withLock { (try take(&state), changes) }
            if let taken {
                wake()
                return taken
            }
            try Task.checkCancellation()
            if .now >= deadline { return nil }
            if timer == nil {
                timer = Task {
                    try? await Task.sleep(until: deadline, clock: .suspending)
                    self.wake()
                }
            }
            await withTaskCancellationHandler {
                await withCheckedContinuation { (sleeper: CheckedContinuation<Void, Never>) in
                    let now = lock.withLock { () -> Bool in
                        if changes != seen || Task.isCancelled || .now >= deadline { return true }
                        sleepers.append(sleeper)
                        return false
                    }
                    if now { sleeper.resume() }
                }
            } onCancel: { wake() }
        }
    }

    private func wake() {
        let all = lock.withLock { () -> [CheckedContinuation<Void, Never>] in
            defer { sleepers = [] }
            return sleepers
        }
        for sleeper in all { sleeper.resume() }
    }
}
