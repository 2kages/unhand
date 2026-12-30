import Foundation

/// What the app and its tunnel have in common.
enum Shared {
    /// The only entitlement both need: iOS opens its folder and its part of the Keychain to them, and to nobody else.
    /// Named after the app, whose ID stands in project.yml.
    static let group = "group." + Bundle.main.bundleIdentifier!.replacingOccurrences(of: ".tunnel", with: "")

    /// Whether AIs may call in. It stands here for the tunnel, which runs before the app can tell it.
    static var isOpen: Bool {
        get { !settings.bool(forKey: "closed") }
        set { settings.set(!newValue, forKey: "closed") }
    }
    private static let settings = UserDefaults(suiteName: group)!

    /// What every conversation did (`core/src/history.rs`). Kept out of backups, as it holds pictures of the screen.
    static let history: URL = {
        var folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)!.appending(path: "history", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
        return folder
    }()
}

/// What the app says to its tunnel, which answers with its status.
struct Word: Codable {
    /// See `handleAppMessage` in the tunnel.
    let what: String
    /// The process of the app.
    let app: pid_t
    /// Whether the app has been on the screen. Siri starts it without.
    let isShown: Bool
}
