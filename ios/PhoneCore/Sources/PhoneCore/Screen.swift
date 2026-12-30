// What is on the screen, as short lines an AI can read and act on.
//
// Where the keyboard begins (in `Screen.init`) is adapted from iphone-control, crates/ictl-ax/src/node.rs,
// Copyright (c) 2026 iphone-control contributors, MIT (ios/licenses/iphone-control-MIT.txt).
import Foundation
import PhoneAX

struct Item: Sendable {
    let object: ObjectRef?
    let kind: String
    let label: String
    let value: String
    let traits: UInt64
    /// On the screen, in points.
    let at: Frame
    /// As the phone gave it: for another process's element, relative to the view that shows it.
    let raw: Frame

    static let inputs: Set = ["TextField", "TextView", "SearchField", "SecureTextField"]

    var isInput: Bool { Self.inputs.contains(kind) }
    /// A field that typed text goes into right now.
    var isEditing: Bool { isInput && traits & TraitBit.isEditing != 0 }
    var middle: Point { Point(x: at.x + at.w / 2, y: at.y + at.h / 2) }
}

struct Screen: Sendable {
    let app: String
    let pid: Int
    /// In points.
    let size: (w: Double, h: Double)
    /// The phone's pixels to a point.
    let dots: Double
    let items: [Item]
    /// How many of the first items belong to a system dialog or banner that lies over the app.
    let over: Int
    let keyboard: Bool
    let isComplete: Bool

    /// Those of the app itself, without what the system shows over it.
    var ofApp: ArraySlice<Item> { items[over...] }

    /// `app`: the front app's elements, the app itself first. `over`: what the system shows over it. `web`: the processes that
    /// draw web pages. `dots`: the phone's pixels to a point.
    init(app: [Element], over: [Element], web: Set<Int>, dots: Double, isComplete: Bool) {
        let root = app.first ?? Element()
        size = (root.frame?.w ?? 0, root.frame?.h ?? 0)
        var single: [Int: Int] = [:]
        for e in app where !web.contains(e.pid) && Node.isKeyChar(e.label) && (e.pid != root.pid || Node.kind(e) == "Key") { single[e.pid, default: 0] += 1 }
        let typing = Set(single.filter { $0.value >= Node.keyboardKeys }.keys)
        keyboard = !typing.isEmpty || app.contains { Node.kind($0) == "Keyboard" && ($0.frame?.h ?? 0) > 60 }

        let above = Self.listed(over, over.map { $0.traits & TraitBit.statusBar != 0 ? nil : $0.frame }, size, typing: [])
        items = above + Self.listed(app, Node.place(app, keyboard: typing.subtracting([root.pid]), web: web), size, typing: typing)
        (self.app, pid, self.dots, self.over, self.isComplete) = (root.label.cleaned, root.pid, dots, above.count, isComplete)
    }

    /// Whether nothing an owner would notice differs.
    func same(_ other: Screen) -> Bool {
        pid == other.pid && items.count == other.items.count && zip(items, other.items).allSatisfy { a, b in
            a.label.same(b.label) && a.value.same(b.value) && abs(a.at.x - b.at.x) < 2 && abs(a.at.y - b.at.y) < 2
        }
    }

    /// The lines for the AI, with places in pixels of the screenshot (`scale` pixels to a point).
    func lines(_ scale: Double) -> String {
        var out = ""
        for (el, item) in items.enumerated() {
            if over > 0, el == 0 { out += "-- System dialog or notification, covering the app:\n" }
            if over > 0, el == over { out += "-- Behind it, in the app:\n" }
            var state: [String] = []
            switch (item.kind, item.value) {
            case (_, ""): break
            case ("Switch", "1"), ("Toggle", "1"): state.append("on")
            case ("Switch", "0"), ("Toggle", "0"): state.append("off")
            case ("Button", "0"), ("Button", "1"): break
            case (_, let value) where value.same(item.label): break
            case (_, let value): state.append("value \"\(Self.short(value))\"")
            }
            if item.traits & TraitBit.selected != 0 { state.append("selected") }
            if item.isEditing { state.append("typing here") }
            if item.traits & TraitBit.notEnabled != 0 { state.append("not enabled") }
            let told = state.isEmpty ? "" : " (\(state.joined(separator: ", ")))"
            out += "[\(el)] \"\(Self.short(item.label))\"\(Self.word(item.kind))\(told) @\(whole(item.middle.x * scale)),\(whole(item.middle.y * scale))\n"
        }
        return out
    }

    private static func word(_ kind: String) -> String {
        switch kind {
        case "Button", "ToolbarButton", "PopUpButton", "MenuButton": " button"
        case "TextField", "TextView", "SearchField": " text field"
        case "SecureTextField": " password field"
        case "Switch", "Toggle": " switch"
        case "Link": " link"
        case "Image": " image"
        case "Icon": " app icon"
        case "Cell": " row"
        case "Slider": " slider"
        case "Tab": " tab"
        case "Alert": " dialog"
        case "Key": " key"
        default: ""
        }
    }

    private static func short(_ s: String) -> String {
        let s = s.cleaned.unicodeScalars.map { $0 == "\"" ? "'" : $0 }
        return s.count <= 300 ? String(s) : String(s.prefix(300)) + "…"
    }

    private static func listed(_ all: [Element], _ places: [Frame?], _ size: (w: Double, h: Double), typing: Set<Int>) -> [Item] {
        var items: [Item] = []
        // For every element: whether it or something around it was left out, and the listed item it is in.
        var hidden = [Bool](repeating: false, count: all.count)
        var within = [Int?](repeating: nil, count: all.count)
        for (i, e) in all.enumerated() {
            let parent = e.parent.flatMap { $0 < i ? $0 : nil }
            hidden[i] = places[i] == nil || parent.map { hidden[$0] } ?? false
            within[i] = parent.flatMap { within[$0] }
            guard let at = places[i], !hidden[i] else { continue }
            let kind = Node.kind(e), isInput = Item.inputs.contains(kind)
            let label = (e.label.isEmpty ? e.placeholder : e.label).cleaned, value = e.value.cleaned
            if parent == nil, kind == "Application" { continue }
            if label.isEmpty, value.isEmpty, !isInput, kind != "Button", kind != "Switch" { continue }
            // Letters of the keyboard: `phone_type` is the way to write.
            if typing.contains(e.pid), Node.isKeyChar(label) || kind == "Key" && !e.identifier.lowercased().contains("return") { continue }
            // A container of the whole screen says nothing about what is on it.
            if !isInput, !["Button", "Image", "StaticText"].contains(kind), at.w * at.h > 0.8 * size.w * size.h { continue }
            let (x, y) = (at.x + at.w / 2, at.y + at.h / 2)
            if at.w < 1 || at.h < 1 || !(0...size.w).contains(x) || !(0...size.h).contains(y) { continue }
            // The parts of a control that only repeat its text.
            if let outer = within[i], ["StaticText", "Image", "Other"].contains(kind), items[outer].label.has(label) { continue }
            within[i] = items.count
            items.append(Item(object: e.object, kind: kind, label: label, value: value, traits: e.traits, at: at, raw: e.frame ?? Frame(x: 0, y: 0, w: 0, h: 0)))
        }
        return items
    }
}

/// A number without what comes after the point.
func whole(_ number: Double) -> String { String(format: "%.0f", number) }
