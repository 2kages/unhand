// What a finger and a keyboard do.
//
// That the question about a paste comes from `dtpasteboardd` was learned from iphone-control (MIT).
import Foundation
import PhoneAX
import PhoneBytes

/// Keys, by their numbers on the keyboard page.
private enum Key {
    static let a: UInt64 = 0x04, v: UInt64 = 0x19, enter: UInt64 = 0x28, delete: UInt64 = 0x2A
    static let right: UInt64 = 0x4F, left: UInt64 = 0x50, down: UInt64 = 0x51, command: UInt64 = 0xE3
}

/// The phone's own buttons, on the consumer page.
private enum Button {
    static let home: UInt64 = 0x40, lock: UInt64 = 0x30, louder: UInt64 = 0xE9, quieter: UInt64 = 0xEA
}

/// Where the fingers are, in points, and for how many milliseconds before the next step. No finger: all are lifted.
typealias Path = [(fingers: [Point], hold: Int)]

/// One finger from one place to another, slowing down to a stop, so that a list doesn't roll on after it.
func slide(_ from: Point, _ to: Point, _ time: Int) -> Path {
    let steps = max(time / 12, 4)
    return (0...steps).map { i in
        let left = 1 - Double(i) / Double(steps), done = 1 - left * left
        return ([Point(x: from.x + (to.x - from.x) * done, y: from.y + (to.y - from.y) * done)], 12)
    } + [([to], 90)]
}

/// Touches count from the corner of the phone held upright, also while an app lies on its side: `left` or right.
func upright(_ at: Point, _ size: (w: Double, h: Double), left: Bool) -> (x: UInt16, y: UInt16) {
    let (x, y) = (min(max(at.x / size.w, 0), 1), min(max(at.y / size.h, 0), 1))
    let (u, v) = size.w <= size.h ? (x, y) : left ? (y, 1 - x) : (1 - y, x)
    return (UInt16((u * 65535).rounded()), UInt16((v * 65535).rounded()))
}

extension Phone {
    /// The size of the screen the phone shows now, in points.
    private func size() throws -> (w: Double, h: Double) {
        guard let size = last?.size, size.w > 0, size.h > 0 else { throw Failure("screen size not known") }
        return size
    }

    private func fingers(_ path: Path) async throws {
        let size = try size(), left = size.w > size.h ? try await orientation() == .landscapeLeft : false
        try await send(path.map { ($0.fingers.map { upright($0, size, left: left) }, $0.hold) })
    }

    func tap(_ at: Point) async throws { try await fingers([([at], 60)]) }

    func doubleTap(_ at: Point) async throws { try await fingers([([at], 50), ([], 80), ([at], 50)]) }

    func hold(_ at: Point) async throws { try await fingers([([at], 900)]) }

    func swipe(_ from: Point, _ to: Point) async throws { try await fingers(slide(from, to, 320)) }

    /// Picks something up and puts it down elsewhere.
    func drag(_ from: Point, _ to: Point) async throws { try await fingers([([from], 700)] + slide(from, to, 800) + [([to], 200)]) }

    /// Two fingers that move apart, or together.
    func zoom(_ at: Point?, larger: Bool) async throws {
        let (w, h) = try size()
        let at = at ?? Point(x: w / 2, y: h / 2)
        let (near, far) = (Point(x: w * 0.05, y: 0), Point(x: w * 0.3, y: 0))
        try await fingers(slide(larger ? near : far, larger ? far : near, 400).map { step in
            let r = step.fingers[0].x
            return ([Point(x: at.x - r, y: at.y - r), Point(x: at.x + r, y: at.y + r)], step.hold)
        })
    }

    private func keys(_ codes: UInt64...) async throws { try await press(0, codes, hold: 12) }

    private func button(_ code: UInt64, hold: Int) async throws { try await press(0x0C, [code], hold: hold) }

    func home() async throws { try await button(Button.home, hold: 40) }

    func appSwitcher() async throws {
        try await home()
        try await pause(80)
        try await home()
    }

    func lock() async throws { try await button(Button.lock, hold: 200) }

    func volume(louder: Bool) async throws { try await button(louder ? Button.louder : Button.quieter, hold: 80) }

    /// From the top edge: notifications on the left side, the control centre on the right.
    func pullDown(_ side: Double) async throws {
        let (w, h) = try size()
        try await fingers(slide(Point(x: w * side, y: 1), Point(x: w * side, y: h * 0.7), 300))
    }

    /// The back button of the page, or the swipe from the left edge that stands for it.
    func back(_ screen: Screen) async throws {
        if let button = screen.ofApp.first(where: { $0.traits & TraitBit.back != 0 }) { return try await tap(button.middle) }
        let (w, h) = try size()
        try await fingers(slide(Point(x: 1, y: h * 0.5), Point(x: w * 0.8, y: h * 0.5), 260))
    }

    /// Moves the content so that what lies in `direction` comes into view, starting at `from` if given.
    func scroll(_ direction: String, from: Point?, keyboard: Bool) async throws {
        let (w, h) = try size()
        let start = from ?? Point(x: w * 0.5, y: h * (keyboard ? 0.3 : 0.5))
        // Bars at both ends of the screen would take the finger for themselves.
        let (top, bottom) = (h * 0.14, h * (keyboard ? 0.5 : 0.84))
        let (tall, wide) = ((bottom - top) * 0.32, w * 0.36)
        let x = start.x, y = min(max(start.y, top + tall), bottom - tall)
        let (low, high) = (Point(x: x, y: y + tall), Point(x: x, y: y - tall))
        let (left, right) = (Point(x: w * 0.5 - wide, y: y), Point(x: w * 0.5 + wide, y: y))
        let way = switch direction {
        case "down": (low, high)
        case "up": (high, low)
        case "right": (right, left)
        case "left": (left, right)
        default: throw Failure("direction: down, up, left, right")
        }
        try await fingers(slide(way.0, way.1, 420))
    }

    /// Where to touch an item now: it is asked again, since the screen may have moved on while the AI was thinking.
    /// nil: it is gone, or shows something else.
    func aim(_ item: Item) async throws -> Point? {
        guard let object = item.object else { return item.middle }
        guard let now = try await element(object), let frame = now.frame else { return nil }
        // A row of a list is used again for other content. Numbers alone may count on ("12 likes").
        let letters = { (s: String) in String(s.unicodeScalars.filter { $0.properties.isAlphabetic }) }
        guard letters(now.label.isEmpty ? now.placeholder : now.label).same(letters(item.label)) else { return nil }
        let (dx, dy) = (frame.x - item.raw.x, frame.y - item.raw.y)
        var at = Point(x: item.middle.x + dx, y: item.middle.y + dy)
        if let p = now.activation {
            let (x, y) = (p.x + item.at.x - item.raw.x, p.y + item.at.y - item.raw.y)
            let (left, top) = (item.at.x + dx, item.at.y + dy)
            if left <= x, x <= left + item.at.w, top <= y, y <= top + item.at.h { at = Point(x: x, y: y) }
        }
        let (w, h) = try size()
        return 0 <= at.x && at.x <= w && 0 <= at.y && at.y <= h ? at : nil
    }

    /// The screen once it has come to rest, or after 3 seconds as it is.
    func settled(_ before: Screen?) async throws -> Screen {
        let start = Bell.Moment.now
        try await pause(300)
        var last = try await read()
        while true {
            // An app may need a moment before anything moves at all.
            let isWaiting = before?.same(last) == true && .now - start < .milliseconds(1300)
            try await pause(150)
            let now = try await read(), isStill = now.same(last)
            last = now
            if isStill && !isWaiting || .now - start > .seconds(3) { return last }
        }
    }

    /// Writes into the field being edited: instead of its text, or after it. Pasted, as keys pass through the phone's
    /// keyboard language.
    func write(_ field: Item, _ text: String, append: Bool) async throws {
        try await keys(Key.command, append ? Key.down : Key.a)
        if text.isEmpty { return append ? () : try await keys(Key.delete) }
        let kept = try? await copied()
        try await copy(text)
        let pasted: Error?
        do {
            try await keys(Key.command, Key.v)
            try await self.pasted(field, text)
            pasted = nil
        } catch { pasted = error }
        // The owner's own clipboard comes back, whatever happened.
        try? await copy(kept ?? "")
        if let pasted { throw pasted }
    }

    /// iOS asks the owner about every paste from outside the app. The owner turned this app on to act for them, so it
    /// presses "Allow Paste" for the text it put there itself, and only for that.
    private func pasted(_ field: Item, _ text: String) async throws {
        let start = Bell.Moment.now
        var asked: Bell.Moment?, isAnswered = false
        let plain = { (s: String) in String(s.precomposedStringWithCanonicalMapping.unicodeScalars.filter { !$0.properties.isWhitespace }) }
        while .now - start < .seconds(9) {
            try await pause(120)
            if let allow = try await pasteQuestion() {
                // The question takes no touch in its first second.
                let since = asked ?? .now
                asked = since
                if .now - since >= .milliseconds(900) {
                    try await tap(allow)
                    (isAnswered, asked) = (true, nil)
                    try await pause(400)
                }
                continue
            }
            // An app waiting for the answer can't be read; ask it only once the question is out of the way.
            if !isAnswered, .now - start < .milliseconds(2500) { continue }
            let now = try await read()
            let shown = now.items.first { $0.object == field.object } ?? now.items.first(where: \.isEditing)
            if let shown, plain(shown.value).has(plain(text)) || plain(shown.label).has(plain(text)) { return }
        }
        throw Failure("typed text did not show up in the field")
    }

    /// The "Allow Paste" button, while iOS asks about a paste of this service.
    private func pasteQuestion() async throws -> Point? {
        let system = try await system()
        guard system.contains(where: { $0.label.has("dtpasteboardd") }) else { return nil }
        let buttons = system.filter { $0.kind == "Button" }
        // In other languages by its place: of the two, the first allows.
        return (buttons.first { ["Allow Paste", "Cho phép dán", "允许粘贴"].contains($0.label) } ?? (buttons.count == 2 ? buttons[0] : nil))?.middle
    }

    /// Types a word of the letters a to z. Much faster than `write`, but the phone's keyboard language decides what they become.
    func spell(_ word: String) async throws {
        for letter in word.utf8 { try await keys(Key.a + UInt64(letter - UInt8(ascii: "a"))) }
        // A word the cursor has left is no longer corrected into another one.
        try await keys(Key.left)
        try await keys(Key.right)
    }

    func enter() async throws { try await keys(Key.enter) }
}
