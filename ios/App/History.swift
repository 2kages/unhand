import Foundation

/// One conversation with an AI: a folder that `core/src/history.rs` writes.
struct Conversation: Identifiable, Hashable {
    let folder: URL
    let client: String, title: String
    let start: Date
    let calls: Int, failed: Int

    var id: String { folder.lastPathComponent }
    /// One line of JSON for each call.
    var file: URL { folder.appending(path: "calls.jsonl") }

    private static var folders: [URL] {
        (try? FileManager.default.contentsOfDirectory(at: Shared.history, includingPropertiesForKeys: nil)) ?? []
    }

    /// The latest first.
    @concurrent static func all() async -> [Conversation] {
        folders.sorted { $0.lastPathComponent > $1.lastPathComponent }.compactMap(Conversation.init)
    }

    /// If it is still going on, what comes next is written to a new folder.
    func delete() { try? FileManager.default.removeItem(at: folder) }

    static func deleteAll() { folders.forEach { try? FileManager.default.removeItem(at: $0) } }

    private init?(folder: URL) {
        guard let start = TimeInterval(folder.lastPathComponent.prefix { $0 != "-" }),
              let data = try? Data(contentsOf: folder.appending(path: "calls.jsonl")) else { return nil }
        let lines = data.split(separator: UInt8(ascii: "\n"))
        let first = lines.prefix(5).compactMap { Call($0, in: folder) }
        guard let opening = first.first else { return nil }
        self.folder = folder
        self.start = Date(timeIntervalSince1970: start)
        client = opening.client
        // What the AI said it was up to, or else the first thing it did.
        title = first.compactMap(\.why).first ?? (first.first { !$0.isLook } ?? opening).did
        calls = lines.count
        failed = lines.count { $0.firstRange(of: Data(#""error":true"#.utf8)) != nil }
    }

    /// In the order they were made.
    @concurrent func all() async -> [Call] {
        ((try? Data(contentsOf: file)) ?? Data()).split(separator: UInt8(ascii: "\n")).compactMap { Call($0, in: folder) }
    }
}

struct Call: Identifiable, Hashable {
    let at: Date
    let client: String, tool: String, did: String
    /// What the AI wanted with it.
    let why: String?
    /// What it sent, a line for each value.
    let sent: String
    let answer: String
    let isFailed: Bool
    let milliseconds: Int
    /// The picture may be gone: the oldest make room for new ones.
    let picture: URL?

    var id: Date { at }
    var isLook: Bool { ["phone_read", "phone_screenshot", "phone_apps"].contains(tool) }

    init?(_ line: Data, in folder: URL) {
        guard let call = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              let at = call["at"] as? TimeInterval, let tool = call["tool"] as? String else { return nil }
        self.at = Date(timeIntervalSince1970: at)
        self.tool = tool
        client = call["client"] as? String ?? "AI"
        did = call["did"] as? String ?? tool
        var with = call["args"] as? [String: Any] ?? [:]
        why = (with.removeValue(forKey: "why") as? String).flatMap { $0.isEmpty ? nil : $0 }
        sent = with.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: "\n")
        answer = call["text"] as? String ?? ""
        isFailed = call["error"] as? Bool ?? false
        milliseconds = call["ms"] as? Int ?? 0
        picture = (call["picture"] as? String).map { folder.appending(path: $0) }
    }
}
