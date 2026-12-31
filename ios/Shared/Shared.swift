import Foundation

/// What the app and its tunnel have in common.
enum Shared {
    /// The only entitlement both need: iOS opens its folder and its part of the Keychain to them, and to nobody else.
    static let group = setting("AppGroup")

    /// The relay (`../relay`) that the AIs call and this phone connects to.
    static let relayHost = setting("RelayHost")

    /// From Config.xcconfig, by way of Info.plist.
    private static func setting(_ name: String) -> String { Bundle.main.object(forInfoDictionaryKey: name) as! String }

    /// Whether AIs may call in. It stands here for the tunnel, which runs before the app can tell it.
    static var isOpen: Bool {
        get { !settings.bool(forKey: "closed") }
        set { settings.set(!newValue, forKey: "closed") }
    }

    /// How long screenshots stay. Nil: never chosen.
    static var keep: Keep? {
        get { (settings.object(forKey: "keepHours") as? Int).map(Keep.init) }
        set { settings.set(newValue?.hours, forKey: "keepHours") }
    }

    /// What the tunnel tells the owner when only Airplane Mode helps and the app is not in front: a title and a line. Nil: nothing,
    /// as the app can't reconnect by itself.
    static var notice: [String]? {
        get { settings.stringArray(forKey: "notice") }
        set { settings.set(newValue, forKey: "notice") }
    }
    private static let settings = UserDefaults(suiteName: group)!

    /// Without a signature, as in the simulator, there is no shared folder.
    private static let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) ?? .cachesDirectory

    /// The AIs that signed in (`core/src/signin.rs`). It holds no token, only what tells one when it comes.
    static let signIns = container.appending(path: "signins.json")

    /// What every conversation did (`core/src/history.rs`). Kept out of backups, as it holds pictures of the screen.
    static let history: URL = {
        var folder = container.appending(path: "history", directoryHint: .isDirectory)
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
    /// What goes with it: the AI for "remove" and "expect", the ids for "apps".
    var with: String?
    /// The process of the app.
    let app: pid_t
    /// Whether the app has been on the screen. Siri starts it without.
    let isShown: Bool
}
