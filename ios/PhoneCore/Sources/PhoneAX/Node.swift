// Ported from iphone-control, crates/ictl-ax/src/node.rs,
// Copyright (c) 2026 iphone-control contributors, MIT (ios/licenses/iphone-control-MIT.txt).
//
// What an element is, by its XCUIElementType, and where it is on the screen.

import Foundation

public enum Node {
    /// The names of XCUIElementType, by its values (Apple's public order).
    static let types = [
        "Any", "Other", "Application", "Group", "Window", "Sheet", "Drawer", "Alert", "Dialog", "Button", "RadioButton",
        "RadioGroup", "CheckBox", "DisclosureTriangle", "PopUpButton", "ComboBox", "MenuButton", "ToolbarButton", "Popover",
        "Keyboard", "Key", "NavigationBar", "TabBar", "TabGroup", "Toolbar", "StatusBar", "Table", "TableRow", "TableColumn",
        "Outline", "OutlineRow", "Browser", "CollectionView", "Slider", "PageIndicator", "ProgressIndicator",
        "ActivityIndicator", "SegmentedControl", "Picker", "PickerWheel", "Switch", "Toggle", "Link", "Image", "Icon",
        "SearchField", "ScrollView", "ScrollBar", "StaticText", "TextField", "SecureTextField", "DatePicker", "TextView",
        "Menu", "MenuItem", "MenuBar", "MenuBarItem", "Map", "WebView", "IncrementArrow", "DecrementArrow", "Timeline",
        "RatingIndicator", "ValueIndicator", "SplitGroup", "Splitter", "RelevanceIndicator", "ColorWell", "HelpTag", "Matte",
        "DockItem", "Ruler", "RulerMarker", "Grid", "LevelIndicator", "Cell", "LayoutArea", "LayoutItem", "Handle",
        "Stepper", "Tab", "TouchBar", "StatusItem",
    ]

    /// The element's type, or a guess from its traits where it has none.
    public static func kind(_ e: Element) -> String {
        let kind = typed(e)
        // The lock screen's passcode field reads as a plain text field.
        return kind == "TextField" && isPasscodeField(e) ? "SecureTextField" : kind
    }

    private static func typed(_ e: Element) -> String {
        if e.xcType > 0, e.xcType < types.count { return types[e.xcType] }
        let guesses = [
            (TraitBit.keyboardKey, "Key"), (TraitBit.searchField, "SearchField"), (TraitBit.textField, "TextField"), (TraitBit.switch, "Switch"),
            (TraitBit.adjustable, "Slider"), (TraitBit.link, "Link"), (TraitBit.button, "Button"), (TraitBit.image, "Image"),
            (TraitBit.staticText, "StaticText"),
        ]
        return guesses.first { e.traits & $0.0 != 0 }?.1 ?? "Other"
    }

    /// The lock screen's passcode field. Its value holds two numbers, how many digits were entered and how many there are, in
    /// either order: "共6位数，已输入2位", "0 of 6 values entered", "0 von 6 Werten eingegeben". Known words in label or value say so. With
    /// none, in a language not listed, a total of 4 or 6 still does if words stand between the numbers: a time, a fraction or a
    /// decimal ("6:00", "2/4", "1.6") is no passcode, and taking it for one made the screen read as locked.
    private static func isPasscodeField(_ e: Element) -> Bool {
        let runs = digitRuns(e.value)
        guard runs.count == 2 else { return false }
        let total = max(runs[0].number, runs[1].number)
        if total == 0 { return false }
        let (label, value) = (e.label.lowercased(), e.value.lowercased())
        return ["密码", "passcode", "champ de code"].contains { label.contains($0) }
            || ["位", "passcode", "digit", "entered", "saisie", "eingegeben", "introducido"].contains { value.contains($0) }
            || ((total == 4 || total == 6) && runs[1].before.contains { $0.properties.isAlphabetic })
    }

    /// The numbers in `text`, each with what stands before it.
    private static func digitRuns(_ text: String) -> [(number: UInt32, before: [Unicode.Scalar])] {
        var (runs, before, digits) = ([(number: UInt32, before: [Unicode.Scalar])](), [Unicode.Scalar](), "")
        func close() {
            guard !digits.isEmpty else { return }
            runs.append((UInt32(digits) ?? .max, before))
            (before, digits) = ([], "")
        }
        for c in text.unicodeScalars {
            if "0"..."9" ~= c {
                digits.unicodeScalars.append(c)
            } else {
                close()
                before.append(c)
            }
        }
        close()
        return runs
    }

    /// A process with this many elements of one character is the keyboard.
    public static let keyboardKeys = 8

    public static func isKeyChar(_ label: String) -> Bool { label.unicodeScalars.count == 1 }

    /// Where each element is on the screen; nil: it is left out.
    ///
    /// Elements of other processes (a keyboard, an extension) come with frames relative to the view that hosts them, which has
    /// `TraitBit.remoteHost` and comes before them. Those without a host (widgets of the home screen) cannot be placed.
    /// `keyboard` and `web`: the processes that are the keyboard, and that draw web pages.
    public static func place(_ elements: [Element], keyboard: Set<Int>, web: Set<Int>) -> [Frame?] {
        let app = elements.first?.pid ?? 0
        // For elements that follow their host instead of being under it: where it was, by process.
        var offsets: [Int: Point] = [:]
        // The host above each element. One process can have several.
        var hosts: [Frame?] = []
        var lastHost: Frame?
        var places: [Frame?] = []
        for (i, e) in elements.enumerated() {
            let host = e.parent.flatMap { hosts.indices.contains($0) ? hosts[$0] : nil }
            if e.traits & TraitBit.remoteHost != 0, let frame = e.frame {
                lastHost = frame
                hosts.append(frame)
            } else {
                if e.pid == app { lastHost = nil }
                hosts.append(host)
            }
            // Under something left out.
            if let parent = e.parent, !places.indices.contains(parent) || places[parent] == nil {
                places.append(nil)
                continue
            }
            guard let frame = e.frame else {
                places.append(Frame(x: 0, y: 0, w: 0, h: 0))
                continue
            }
            if i == 0 || e.pid == app {
                places.append(frame)
                continue
            }
            func fits(_ host: Frame) -> Bool { frame.w <= host.w + 1 && frame.h <= host.h + 1 }
            var offset = offsets[e.pid]
            if let host, fits(host) {
                offset = Point(x: host.x, y: host.y)
                if offsets[e.pid] == nil { offsets[e.pid] = offset }
            } else if host == nil, offset == nil, let lastHost, fits(lastHost) {
                offset = Point(x: lastHost.x, y: lastHost.y)
                offsets[e.pid] = offset
            }
            if let offset {
                places.append(Frame(x: frame.x + offset.x, y: frame.y + offset.y, w: frame.w, h: frame.h))
            } else if keyboard.contains(e.pid) {
                // Kept even so: it tells that the keyboard is shown.
                places.append(Frame(x: 0, y: 0, w: 0, h: 0))
            } else {
                // A web page is listed without a host, in points of the screen.
                places.append(web.contains(e.pid) ? frame : nil)
            }
        }
        return places
    }
}
