import Foundation

/// An AI that has used this phone, and still can.
struct User: Identifiable, Hashable {
    let name: String
    let lastUsed: Date

    var id: String { name }

    /// Those that history knows, the latest first. `cut`: when the owner changed the address. What came before had the old one.
    static func all(_ history: [Conversation], cut: Date?) -> [User] {
        var last: [String: Date] = [:]
        for talk in history { last[talk.client] = max(last[talk.client] ?? .distantPast, talk.end) }
        return last.filter { $0.value > cut ?? .distantPast }.map { User(name: $0.key, lastUsed: $0.value) }.sorted { ($0.lastUsed, $1.name) > ($1.lastUsed, $0.name) }
    }
}
