import Foundation

/// What a call did, in the language of the app. The core says it in English (`describe` in `core/src/tools.rs`); this words it
/// again from the tool and its values, which also works for calls from before the app spoke English.
enum CallTitle {
    /// `did`: what the core wrote. It has the name of what was touched, which only the core knows.
    static func of(_ tool: String, _ with: [String: Any], did: String?) -> String {
        guard let title = title(tool, with, touched: did.flatMap(quoted)) else { return did ?? tool }
        let times = min(max(with["times"] as? Int ?? 1, 1), 10)
        let isRepeated = times > 1 && ["scroll", "volume_up", "volume_down"].contains((with["action"] ?? with["button"]) as? String)
        return String(localized: title) + (isRepeated ? " × \(times)" : "")
    }

    private static func title(_ tool: String, _ with: [String: Any], touched: String?) -> LocalizedStringResource? {
        let value = { (key: String) in String((with[key] as? String ?? "").prefix(60)) }
        let text = value("text")
        switch tool {
        case "phone_read": return .didRead
        case "phone_screenshot": return .didScreenshot
        case "phone_wait" where text.isEmpty: return .didWaitChange
        case "phone_wait": return with["gone"] as? Bool == true ? .didWaitGone(text: text) : .didWaitText(text: text)
        case "phone_apps": return .didApps
        case "phone_talk": return .didTalk
        case "phone_open" where value("app").isEmpty: return .didOpenPage(host: URL(string: with["url"] as? String ?? "")?.host() ?? "")
        case "phone_open": return .didOpen(app: value("app"))
        case "phone_close": return .didClose(app: value("app"))
        case "phone_type": return .didType(text: text)
        case "phone_clipboard": return text.isEmpty ? .didClipRead : .didClipCopy(text: text)
        case "phone_touch": break
        case "phone_button": break
        default: return nil
        }
        switch (value("action"), value("button")) {
        case ("tap", _): return touched.map { .didTapOn(name: $0) } ?? .didTap
        case ("double_tap", _): return .didDoubleTap
        case ("long_press", _): return .didHold
        case ("swipe", _): return .didSwipe
        case ("drag", _): return .didDrag
        case ("scroll", _): return .didScroll
        case ("zoom_in", _): return .didZoomIn
        case ("zoom_out", _): return .didZoomOut
        case (_, "back"): return .didBack
        case (_, "home"): return .didHome
        case (_, "recents"): return .didRecents
        case (_, "notifications"): return .didNotifications
        case (_, "control_center"): return .didControlCenter
        case (_, "volume_up"): return .didVolumeUp
        case (_, "volume_down"): return .didVolumeDown
        case (_, "lock"): return .didLock
        default: return nil
        }
    }

    /// What stands in “…”.
    private static func quoted(_ text: String) -> String? {
        text.firstMatch(of: /“(.+)”/).map { String($0.1) }
    }

    static func symbol(for tool: String) -> String {
        switch tool {
        case "phone_read": "text.viewfinder"
        case "phone_screenshot": "camera.viewfinder"
        case "phone_wait": "hourglass"
        case "phone_apps", "phone_open", "phone_close": "square.grid.2x2"
        case "phone_touch": "hand.tap"
        case "phone_button": "button.horizontal"
        case "phone_type": "keyboard"
        case "phone_clipboard": "doc.on.clipboard"
        default: "circle"
        }
    }
}
