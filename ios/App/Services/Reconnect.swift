import CallKit
import CoreTelephony
import UIKit

/// On mobile data iOS lets nobody in to control the phone, but in Airplane Mode it does. No app can turn that on. A shortcut can: the
/// owner adds it once, and from then on the app has it run. It turns Airplane Mode on, waits ten seconds and turns it off.
struct Reconnect {
    /// Where the owner gets it. An app may not add one by itself.
    let page: URL
    var open: (URL) -> Void = { UIApplication.shared.open($0) }
    /// Airplane Mode would end a call.
    var isInCall: () -> Bool = { calls.calls.contains { !$0.hasEnded } }
    /// Whether this iPhone has mobile data, so that it can leave Wi-Fi at all.
    var hasMobileData: () -> Bool = { telephony.serviceCurrentRadioAccessTechnology?.isEmpty == false }
    private static let calls = CXCallObserver()
    private static let telephony = CTTelephonyNetworkInfo()

    /// What the app knows of the shortcut, as iOS doesn't say which ones there are. The raw value is stored.
    enum Known: String {
        /// Never added, or gone.
        case missing
        /// Its page was opened, so it may be there.
        case offered
        /// It has run.
        case works
    }

    /// How it ended. Shortcuts opens an address of this app then: the app's own id, and this word.
    enum End: String { case done, stopped, failed }
    static let scheme = Bundle.main.bundleIdentifier!
    static func end(_ url: URL) -> End? { url.scheme == scheme.lowercased() ? url.host().flatMap(End.init) : nil }

    /// Nil: this build has none, see Config.xcconfig.
    static let live: Self? = {
        guard let id = Bundle.main.object(forInfoDictionaryKey: "ReconnectShortcut") as? String, !id.isEmpty else { return nil }
        return URL(string: "https://www.icloud.com/shortcuts/\(id)").map { Self(page: $0) }
    }()

    /// Shortcuts runs it, and comes back here.
    static let run: URL = {
        var url = URLComponents(string: "shortcuts://x-callback-url/run-shortcut")!
        let back = { (end: End) in "\(scheme)://\(end.rawValue)" }
        url.queryItems = [("name", "Reconnect Unhand"), ("x-success", back(.done)), ("x-cancel", back(.stopped)), ("x-error", back(.failed))].map(URLQueryItem.init)
        return url.url!
    }()
}
