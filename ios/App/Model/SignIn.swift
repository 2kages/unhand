import Foundation

/// An AI that signs in, from its question to the end of it (`../docs/protocol.md`). The one that the owner went to add comes in
/// without a question. The tunnel holds the question; this follows it and says how it ended.
struct SignIn: Equatable {
    enum Stage: Equatable {
        case asking
        /// The owner allowed it. The AI is in once it has fetched its access, some seconds later.
        case waiting(since: Date)
        case connected, late
    }
    private(set) var asking: Status.Asking
    private(set) var stage = Stage.asking
    /// Who was in before.
    private let before: Set<String>

    /// Nil: nobody asks.
    init?(_ status: Status?) {
        guard let status, let asking = status.asking else { return nil }
        self.asking = asking
        before = Set((status.grants ?? []).map(\.grant))
    }

    /// It is in already.
    init(arrived ai: Status.Grant) {
        (asking, stage, before) = (.init(name: ai.name, host: ai.host, sure: ai.sure), .connected, [])
    }

    /// `status`: what the tunnel says to the owner's yes. Nil: it didn't hear it, and the question stays.
    mutating func allowed(_ status: Status?) {
        guard let status, let isIn = status.allowed else { return }
        stage = isIn ? .waiting(since: .now) : .late
        follow(status)
    }

    mutating func follow(_ status: Status?) {
        guard let status else { return }
        if stage != .asking, status.grants?.contains(where: { !before.contains($0.grant) }) == true { stage = .connected }
        // A newer question takes the place of an older one.
        if let next = status.asking, next != asking || stage != .asking, let new = SignIn(status) { self = new }
        switch stage {
        case .asking where status.asking == nil: stage = .late
        // The code that the AI got is good for a minute.
        case .waiting(let since) where since.timeIntervalSinceNow < -60: stage = .late
        default: break
        }
    }
}

/// An AI that can use this phone.
struct User: Identifiable, Hashable {
    let name: String
    /// How it signed in. Nil: it has the address with the key.
    var grant: Status.Grant?
    var lastUsed: Date?

    var id: String { grant?.grant ?? name }

    /// Those that signed in, and those that history knows. `cut`: when the owner took the access of an AI away, or, for "", of all
    /// that had the address with the key. What they did before doesn't count.
    static func all(grants: [Status.Grant], history: [Conversation], cut: [String: Date]) -> [User] {
        var last: [String: Date] = [:]
        for talk in history { last[talk.client] = max(last[talk.client] ?? .distantPast, talk.end) }
        let signedIn = grants.map { User(name: $0.name, grant: $0, lastUsed: last[$0.name].flatMap { [since = $0.since] in $0.timeIntervalSince1970 >= since ? $0 : nil }) }
        let names = Set(grants.map(\.name))
        let withKey = last.filter { name, end in !names.contains(name) && end > max(cut[name] ?? .distantPast, cut[""] ?? .distantPast) }
        let all = signedIn + withKey.map { User(name: $0.key, lastUsed: $0.value) }
        let when = { (user: User) in user.lastUsed ?? user.grant.map { Date(timeIntervalSince1970: $0.since) } ?? .distantPast }
        return all.sorted { (when($0), $1.name) > (when($1), $0.name) }
    }
}
