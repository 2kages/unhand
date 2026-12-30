import Foundation

/// Why something did not work, in words for a log or for the app to tell apart.
public struct Failure: Error, CustomStringConvertible, Sendable {
    public let why: String
    public init(_ why: String) { self.why = why }
    public var description: String { why }
}

/// A connection: bytes in order, both ways. One task may read while another writes; two that read, or two that write, may not.
public protocol ByteStream: AnyObject, Sendable {
    /// At least one byte, at most `max`. Empty: the other side has ended it. Waits; a cancelled task is let go with an error.
    func read(upTo max: Int) async throws -> Data
    /// Returns when all of it is on its way.
    func write(_ data: Data) async throws
    /// Nothing more comes or goes. Whoever waits in `read` or `write` is let go. May be called twice.
    func close()
}

extension ByteStream {
    /// Exactly `count` bytes. Throws if the other side ends it before.
    public func read(exactly count: Int) async throws -> Data {
        var all = Data(capacity: count)
        while all.count < count {
            let more = try await read(upTo: count - all.count)
            guard !more.isEmpty else { throw Failure("closed after \(all.count) of \(count) bytes") }
            all.append(more)
        }
        return all
    }
}

/// Opens connections to ports of the phone, through whatever leads there.
public protocol Dialer: Sendable {
    func connect(port: UInt16) async throws -> ByteStream
}

/// The phone's own services by the names it lists them under, such as "com.apple.coredevice.appservice".
public protocol Services: Sendable {
    /// A new connection to that service. Throws if the phone lists none of that name.
    func open(_ service: String) async throws -> ByteStream
}

/// The answer of `work`, or a failure "`what`: timed out" after `seconds`, at which `work` is cancelled.
public func within<T: Sendable>(_ what: String, _ seconds: Double, _ work: @escaping @Sendable () async throws -> T) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask(operation: work)
        group.addTask {
            try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            throw Failure("\(what): timed out")
        }
        defer { group.cancelAll() }
        return try await group.next()!
    }
}
