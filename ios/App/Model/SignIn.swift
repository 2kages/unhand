import Foundation

/// An AI that asks to sign in, from its question to the end of it (`../docs/protocol.md`). The tunnel holds the question; this
/// follows it and says how it ended.
struct SignIn: Equatable {
    enum Stage: Equatable {
        case asking
        /// The owner tapped a number. The AI is in once it has fetched its access, some seconds after the right one.
        case waiting(since: Date)
        case connected, wrong, late
    }
    private(set) var asking: Status.Asking
    private(set) var stage = Stage.asking
    /// Who was in before.
    private let before: Set<String>
    /// Whether it was the right number. Nil: a tunnel that doesn't say.
    private var isRight: Bool?

    /// Nil: nobody asks.
    init?(_ status: Status?) {
        guard let status, let asking = status.asking else { return nil }
        self.asking = asking
        before = Set((status.grants ?? []).map(\.grant))
    }

    /// `status`: what the tunnel says after the tap. Nil: it didn't hear it, and the question stays.
    mutating func tapped(_ status: Status?) {
        guard let status, status.asking != asking else { return }
        isRight = status.right
        stage = isRight == false ? .wrong : .waiting(since: .now)
        follow(status)
    }

    /// `patience`: how long to wait for the AI without knowing whether the number was right.
    mutating func follow(_ status: Status?, patience: TimeInterval = 15) {
        guard let status else { return }
        if stage != .asking, status.grants?.contains(where: { !before.contains($0.grant) }) == true { stage = .connected }
        // A newer question takes the place of an older one.
        if let next = status.asking, next != asking, let new = SignIn(status) { self = new }
        switch stage {
        case .asking where status.asking == nil: stage = .late
        // The code that the AI got for the right number is good for a minute.
        case .waiting(let since) where isRight == true && since.timeIntervalSinceNow < -60: stage = .late
        case .waiting(let since) where isRight == nil && since.timeIntervalSinceNow < -patience: stage = .wrong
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
