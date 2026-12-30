// What every conversation did on the phone, for its owner to look up later. It is kept on the phone and nowhere else.
//
// One folder per conversation, `<start>-<hash>`, with a line for every call in `calls.jsonl` and the pictures they name.
import CryptoKit
import Foundation

struct History: Sendable {
    static let calls = "calls.jsonl"
    /// Calls that don't name their conversation belong to a new one after such a pause.
    private static let pause = 30.0 * 60
    /// The room for pictures. Beyond it the oldest go; what was done stays.
    private static let room = 500 << 20

    let place: URL

    /// `from`: who called (`caller` in `relay/src/index.js`). `call`: what to write down.
    func add(_ from: JSON, at: Date, _ call: [String: Any], picture: Data?) throws {
        let folder = try conversation(from, at)
        var call = call
        if let picture {
            let name = "\(Int(at.timeIntervalSince1970 * 1000)).jpg"
            try picture.write(to: folder.appending(path: name))
            call["picture"] = name
        }
        call["at"] = at.timeIntervalSince1970
        call["client"] = from["client"].value ?? NSNull()
        let file = open(folder.appending(path: Self.calls).path, O_WRONLY | O_CREAT | O_APPEND, 0o644)
        guard file >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        try FileHandle(fileDescriptor: file, closeOnDealloc: true).write(contentsOf: Data((written(call) + "\n").utf8))
    }

    private func conversation(_ from: JSON, _ at: Date) throws -> URL {
        let hash = hex(SHA256.hash(data: Data((from["session"].string ?? "").utf8)).prefix(6))
        let last = Self.listed(place).last { $0.lastPathComponent.hasSuffix(hash) }
        let isUsed = { (folder: URL) in
            let changed = try? FileManager.default.attributesOfItem(atPath: folder.appending(path: Self.calls).path)[.modificationDate] as? Date
            return changed.map { at.timeIntervalSince($0) < Self.pause } ?? false
        }
        if let last, from["lasting"].bool == true || isUsed(last) { return last }
        try makeRoom(Self.room)
        let folder = place.appending(path: "\(Int(at.timeIntervalSince1970))-\(hash)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    func makeRoom(_ room: Int) throws {
        var room = room
        for picture in Self.listed(place).reversed().lazy.flatMap({ Self.listed($0).reversed() }) where picture.pathExtension == "jpg" {
            let size = try FileManager.default.attributesOfItem(atPath: picture.path)[.size] as? Int ?? 0
            room = max(0, room - size)
            if room == 0 { try FileManager.default.removeItem(at: picture) }
        }
    }

    /// What is in a folder, the oldest first: every name begins with a time.
    static func listed(_ folder: URL) -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted().map { folder.appending(path: $0) }
    }

    /// A call for the history, without the picture.
    static func call(_ tool: String, _ args: JSON, did: String, took: Duration, error: Bool, text: String) -> [String: Any] {
        ["tool": tool, "args": args.value ?? NSNull(), "did": did, "ms": Int(took / .milliseconds(1)), "error": error, "text": text]
    }
}
