import Foundation

/// How long screenshots stay. The app deletes older ones while it is in front, and its tunnel while it is not.
struct Keep: Hashable {
    let hours: Int
    static let day = Keep(hours: 24)

    /// Deletes the older screenshots of every conversation in `history`. The steps stay.
    func clean(_ history: URL) {
        let files = FileManager.default, start = Date.now.timeIntervalSince1970 - Double(hours) * 3600
        for folder in (try? files.contentsOfDirectory(at: history, includingPropertiesForKeys: nil)) ?? [] {
            for file in (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where file.pathExtension == "jpg" {
                // The core calls them by the time they were taken.
                guard let taken = Double(file.deletingPathExtension().lastPathComponent), taken / 1000 < start else { continue }
                try? files.removeItem(at: file)
            }
        }
    }
}
