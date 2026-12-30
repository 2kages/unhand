// The tools the AI sees. Their names and arguments are listed in `relay/src/tools.js`.
import Foundation
import PhoneBytes

struct Reply: Sendable {
    let text: String
    /// A JPEG.
    var image: Data?
    var isError = false

    init(_ text: String) { self.text = text }

    init(failed why: String) { (text, isError) = ("ERROR: \(Tools.explain(why))", true) }
}

enum Tools {
    /// What the owner asks of Siri (`App/Talk.swift`). The relay lists it to no AI.
    static let talk = "phone_talk"

    /// What went wrong, in words the AI can pass on to the owner.
    static func explain(_ why: String) -> String {
        switch why {
        case Reason.notPaired: "The iPhone no longer accepts its pairing. Ask the user to open the Unhand app and pair again."
        case Reason.noService: "The iPhone has not opened its control service. Ask the user to open the Unhand app and tap Try again."
        case Reason.onMobile: "Unhand was started while the iPhone was on mobile data, so it cannot control the phone yet. Ask the user to connect to Wi-Fi and open that app once, or to turn on Airplane Mode for about 10 seconds and then turn it off. Once control is open, mobile data works too."
        case Reason.noTunnel: "The VPN of Unhand is off. Ask the user to open the Unhand app and turn on \"Allow control\"."
        case Reason.noImage: "The iPhone lacks Apple's control package. Ask the user to open the Unhand app once to load it."
        case _ where why.contains("nothing read"): "The screen could not be read. The iPhone may be locked, or its screen off: ask the user to unlock it, then try again."
        default: why
        }
    }

    /// A command in words, for the history. What was touched is added in quotes once it is known. The app shows its own words
    /// in the language of its owner (`App/Features/History/CallTitle.swift`), and takes from here what stands in the quotes.
    static func describe(_ tool: String, _ a: JSON) -> String {
        let text = { (key: String) in a[key].string.map { $0.prefix(scalars: 60) } ?? "" }
        let often = { (what: String) in times(a) > 1 ? "\(what) \(times(a)) times" : what }
        switch (tool, text("action"), text("button")) {
        case ("phone_read", _, _): return "Read the screen"
        case ("phone_screenshot", _, _): return "Took a screenshot"
        case ("phone_wait", _, _) where text("text").isEmpty: return "Waited for the screen to change"
        case ("phone_wait", _, _) where a["gone"].bool == true: return "Waited for “\(text("text"))” to go"
        case ("phone_wait", _, _): return "Waited for “\(text("text"))”"
        case ("phone_apps", _, _): return "Looked at the list of apps"
        case (talk, _, _): return "Greeted ChatGPT Voice and left it in the background"
        case ("phone_open", _, _) where text("app").isEmpty:
            let parts = a["url"].string?.split(separator: "/", omittingEmptySubsequences: false) ?? []
            return "Opened \(parts.count > 2 ? String(parts[2]) : "")"
        case ("phone_open", _, _): return "Opened \(text("app"))"
        case ("phone_close", _, _): return "Closed \(text("app"))"
        case ("phone_type", _, _): return "Typed “\(text("text"))”"
        case ("phone_clipboard", _, _) where text("text").isEmpty: return "Read the clipboard"
        case ("phone_clipboard", _, _): return "Copied “\(text("text"))”"
        case (_, "tap", _): return "Tapped"
        case (_, "double_tap", _): return "Double-tapped"
        case (_, "long_press", _): return "Touched and held"
        case (_, "swipe", _): return "Swiped"
        case (_, "drag", _): return "Dragged"
        case (_, "scroll", _): return often("Scrolled")
        case (_, "zoom_in", _): return "Zoomed in"
        case (_, "zoom_out", _): return "Zoomed out"
        case (_, _, "back"): return "Went back"
        case (_, _, "home"): return "Went to the Home Screen"
        case (_, _, "recents"): return "Opened the app switcher"
        case (_, _, "notifications"): return "Opened notifications"
        case (_, _, "control_center"): return "Opened Control Center"
        case (_, _, "volume_up"): return often("Volume up")
        case (_, _, "volume_down"): return often("Volume down")
        case (_, _, "lock"): return "Locked the phone"
        default: return tool
        }
    }

    static func times(_ a: JSON) -> Int { Int(min(max(a["times"].uint ?? 1, 1), 10)) }
}
