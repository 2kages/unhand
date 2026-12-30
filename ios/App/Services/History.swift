import Foundation

/// What every conversation with an AI did. `core/src/history.rs` writes it, a folder for each conversation.
struct History {
    let folder: URL

    /// The latest first. Without the checks of this app.
    @concurrent func all() async -> [Conversation] {
        folders.sorted { $0.lastPathComponent > $1.lastPathComponent }.compactMap(Conversation.init).filter { !Call.own.contains($0.client) }
    }

    /// What an AI has done on this phone, its latest three calls. A call that failed doesn't show that it works.
    @concurrent func latest(since start: Date) async -> (client: String, calls: [Call])? {
        let changed = { (folder: URL) in
            (try? FileManager.default.attributesOfItem(atPath: folder.appending(path: "calls.jsonl").path))?[.modificationDate] as? Date ?? .distantPast
        }
        // One conversation may go on for days, so the latest call need not be in the newest folder.
        for (folder, _) in folders.map({ ($0, changed($0)) }).filter({ $1 >= start }).sorted(by: { $0.1 > $1.1 }) {
            let calls = Call.all(in: folder).filter { $0.at >= start && $0.isByAI && !$0.isFailed }
            if let last = calls.last { return (last.client, calls.suffix(3)) }
        }
        return nil
    }

    /// Deletes the screenshots from before `date`. The steps stay.
    @concurrent func deletePictures(before date: Date) async {
        for folder in folders {
            for file in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where file.pathExtension == "jpg" {
                // The core calls them by the time they were taken.
                guard let taken = Double(file.deletingPathExtension().lastPathComponent), taken / 1000 < date.timeIntervalSince1970 else { continue }
                try? FileManager.default.removeItem(at: file)
            }
        }
    }

    func deleteAll() { folders.forEach { try? FileManager.default.removeItem(at: $0) } }

    private var folders: [URL] {
        (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
    }
}

/// How long screenshots stay. The raw value is stored.
enum Keep: Int, CaseIterable, Identifiable {
    case day = 1, week = 7, month = 30

    var id: Self { self }
    var name: LocalizedStringResource {
        switch self {
        case .day: .pics24H
        case .week: .pics7D
        case .month: .pics30D
        }
    }
    var start: Date { .now - Double(rawValue) * 86400 }
}

struct Conversation: Identifiable, Hashable {
    let folder: URL
    let client: String, title: String
    /// Of its first call, and of its last.
    let start: Date, end: Date
    let calls: Int, failed: Int

    var id: String { folder.lastPathComponent }
    /// One line of JSON for each call.
    var file: URL { folder.appending(path: "calls.jsonl") }

    init?(folder: URL) {
        guard let start = TimeInterval(folder.lastPathComponent.prefix { $0 != "-" }),
              let data = try? Data(contentsOf: folder.appending(path: "calls.jsonl")) else { return nil }
        let lines = data.split(separator: UInt8(ascii: "\n"))
        let first = lines.prefix(5).compactMap { Call($0, in: folder) }
        guard let opening = first.first else { return nil }
        self.folder = folder
        self.start = Date(timeIntervalSince1970: start)
        end = lines.last.flatMap { Call($0, in: folder)?.at } ?? opening.at
        client = opening.client
        // What the AI said it was up to, or else the first thing it did.
        title = first.compactMap(\.why).first ?? (first.first { !$0.isLook } ?? opening).title
        calls = lines.count
        failed = lines.count { $0.firstRange(of: Data(#""error":true"#.utf8)) != nil }
    }

    /// In the order they were made.
    @concurrent func all() async -> [Call] { Call.all(in: folder) }

    /// If it is still going on, what comes next is written to a new folder.
    func delete() { try? FileManager.default.removeItem(at: folder) }
}

struct Call: Identifiable, Hashable {
    let at: Date
    let client: String, tool: String
    /// What it did, in the language of the app.
    let title: String
    /// What the AI wanted with it.
    let why: String?
    /// What it sent, a line for each value.
    let sent: String
    let answer: String
    let isFailed: Bool
    let milliseconds: Int
    /// The picture may be gone, see `Keep`. The core also deletes the oldest when they take too much room.
    let picture: URL?

    var id: Date { at }
    var isLook: Bool { ["phone_read", "phone_screenshot", "phone_apps"].contains(tool) }
    /// Not the test of this app, nor Siri's greeting, which the core writes down as well.
    var isByAI: Bool { !Self.own.contains(client) }
    /// Whether the screenshot was still there when this was read.
    let hasPicture: Bool
    static func seconds(_ seconds: Double) -> String { seconds.formatted(.number.precision(.fractionLength(1)).locale(Language.now.locale)) }
    static let own = [AddressCall.client, AddressCall.formerClient, "Siri"]

    static func all(in folder: URL) -> [Call] {
        ((try? Data(contentsOf: folder.appending(path: "calls.jsonl"))) ?? Data()).split(separator: UInt8(ascii: "\n")).compactMap { Call($0, in: folder) }
    }

    init?(_ line: Data, in folder: URL) {
        guard let call = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              let at = call["at"] as? TimeInterval, let tool = call["tool"] as? String else { return nil }
        self.at = Date(timeIntervalSince1970: at)
        self.tool = tool
        client = call["client"] as? String ?? "AI"
        var with = call["args"] as? [String: Any] ?? [:]
        title = CallTitle.of(tool, with, did: call["did"] as? String)
        why = (with.removeValue(forKey: "why") as? String).flatMap { $0.isEmpty ? nil : $0 }
        sent = with.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: "\n")
        answer = call["text"] as? String ?? ""
        isFailed = call["error"] as? Bool ?? false
        milliseconds = call["ms"] as? Int ?? 0
        picture = (call["picture"] as? String).map { folder.appending(path: $0) }
        hasPicture = picture.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
    }
}
