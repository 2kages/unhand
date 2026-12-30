// Ported from iphone-control, crates/ictl-ax/src/lib.rs and session.rs,
// Copyright (c) 2026 iphone-control contributors, MIT (ios/licenses/iphone-control-MIT.txt).

import Foundation

public enum AxError: Error, Equatable, CustomStringConvertible, Sendable {
    /// The connection, or what came over it.
    case io(String)
    case archive(String)
    /// What the phone answered.
    case `protocol`(String)
    /// The phone takes what is sent and does not answer: its screen reader hangs. (A connection that takes nothing is `io`.)
    case timeout(TimeoutDetail)
    case closed

    public var description: String {
        switch self {
        case .io(let why), .protocol(let why): "remoteAXService: \(why)"
        case .archive(let why): "remoteAXService: archive: \(why)"
        case .timeout(let detail): "remoteAXService: no answer to \(detail) in time"
        case .closed: "remoteAXService: connection closed"
        }
    }
}

/// What was being done when the time ran out.
public enum TimeoutPhase: String, Sendable {
    /// Waiting for another request to be done.
    case lock
    /// The time was up before anything was sent.
    case budget
    case write
    case reply
}

/// What did not come in time. Never carries text of the screen.
public struct TimeoutDetail: Equatable, CustomStringConvertible, Sendable {
    /// The request, by the name of its type.
    public var op: String
    public var phase: TimeoutPhase
    public var waited: Duration
    public var budget: Duration
    /// Answers to other requests that were passed over meanwhile.
    public var skippedReplies: Int
    public var sessionAge: Duration
    /// Since the phone sent anything at all; nil: it never did.
    public var sinceLastFrame: Duration?

    public var description: String {
        func ms(_ time: Duration) -> String { "\(Int(time / .milliseconds(1)))ms" }
        let skipped = skippedReplies > 0 ? ", skipped=\(skippedReplies)" : ""
        let last = sinceLastFrame.map(ms) ?? "none"
        return "\(op) [phase=\(phase.rawValue), waited=\(ms(waited))/\(ms(budget))\(skipped), session=\(ms(sessionAge)), last_frame=\(last)]"
    }
}
