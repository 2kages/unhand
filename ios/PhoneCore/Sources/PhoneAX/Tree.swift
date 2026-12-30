// Ported from iphone-control, crates/ictl-ax/src/tree.rs,
// Copyright (c) 2026 iphone-control contributors, MIT (ios/licenses/iphone-control-MIT.txt).
//
// Elements as the phone's screen reader describes them. The numbers of the attributes are those of Apple's
// AccessibilityPlatformTranslation as iOS 27 answers them. They are not public; they were found by trying.

import Foundation

/// In screen points.
public struct Point: Hashable, Sendable {
    public var x, y: Double
    public init(x: Double, y: Double) { (self.x, self.y) = (x, y) }
}

/// In screen points.
public struct Frame: Hashable, Sendable {
    public var x, y, w, h: Double
    public init(x: Double, y: Double, w: Double, h: Double) { (self.x, self.y, self.w, self.h) = (x, y, w, h) }
}

public enum Attr {
    public static let activationPoint = 1
    static let attributedLabel = 3
    static let children = 8
    /// Children in VoiceOver's order.
    static let navigationOrder = 9
    public static let frame = 21
    static let identifier = 25
    static let isElement = 26
    static let enabled = 27
    static let focused = 28
    static let selected = 30
    static let visible = 32
    public static let label = 33
    public static let placeholder = 42
    /// Selected text: an `NSValue` with `NS.special = 4`, `location` and `length` in UTF-16 units. `location` is 2147483647
    /// when there is none.
    static let selectedTextRange = 47
    static let value = 53
    /// The value as the app gave it. It comes with the others at once, while `value` is fetched from the app by itself.
    static let rawValue = 54
    /// XCUIElementType.
    public static let automationType = 61
    static let isRemote = 66
    public static let traits = 77
    /// Empty when there is only a caret.
    static let selectedText = 86
    /// What Voice Control calls it, a list. On the space key it is in the keyboard's own language, whatever that of the phone.
    static let userInputLabels = 87

    /// What a walk asks of each element: only what the phone answers without going to the app once more per element. Whether it
    /// is enabled, selected or focused is in the traits, and `navigationOrder` is asked for only where there are no children.
    static let walk = [children, frame, identifier, label, placeholder, rawValue, automationType, traits]

    /// What is asked of the last keys of a keyboard.
    static let keyboardKey = [children, navigationOrder, identifier, label, automationType, traits, userInputLabels]
}

/// UIAccessibilityTraits, private ones included, as seen on iOS 27.
public enum TraitBit {
    public static let button: UInt64 = 1
    public static let link: UInt64 = 1 << 1
    public static let image: UInt64 = 1 << 2
    public static let selected: UInt64 = 1 << 3
    public static let keyboardKey: UInt64 = 1 << 5
    public static let staticText: UInt64 = 1 << 6
    public static let notEnabled: UInt64 = 1 << 8
    public static let searchField: UInt64 = 1 << 10
    public static let adjustable: UInt64 = 1 << 12
    public static let textField: UInt64 = 1 << 18
    /// A field being edited: typed keys go into it. Set as that begins (in Safari about 0.4 s after the tap on a page's field,
    /// in an app at once). The focused attribute does not tell: while no field of a web page is edited, all read as focused.
    public static let isEditing: UInt64 = 1 << 21
    /// What is in the system's status bar.
    public static let statusBar: UInt64 = 1 << 23
    /// The button to the page before.
    public static let back: UInt64 = 1 << 27
    /// Buttons of a tab bar. `Attr.value` makes "0" or "1" of whether one is selected; `Attr.rawValue` does not.
    public static let tabButton: UInt64 = 1 << 28
    /// A view that shows another process's elements. They come right after it, with frames relative to it.
    public static let remoteHost: UInt64 = 1 << 34
    public static let `switch`: UInt64 = 1 << 53
}

/// One element.
public struct Element: Equatable, Sendable {
    public var object: ObjectRef?
    /// Where the parent is in the same list; nil for the first one, the app.
    public var parent: Int?
    public var depth = 0
    public var label = ""
    public var value = ""
    public var placeholder = ""
    public var identifier = ""
    /// For another process's elements: relative to the view that shows them, see `Node.place`.
    public var frame: Frame?
    public var activation: Point?
    /// XCUIElementType.
    public var xcType = 0
    public var traits: UInt64 = 0
    public var isElement = false
    public var enabled = false
    public var selected = false
    public var focused = false
    public var visible = false
    public var remote = false
    /// In UTF-16 units, if asked for.
    public var selectedRange: NSRange?
    public var selectedText = ""
    public var userInputLabels: [String] = []

    public init() {}

    public var pid: Int { object?.pid ?? 0 }
}

func objectRef(_ obj: Obj) -> ObjectRef? {
    guard obj.className == "AXPTranslationObject" else { return nil }
    return ObjectRef(
        pid: Int(truncatingIfNeeded: obj.field("pid")?.asInt ?? 0), id: UInt64(truncatingIfNeeded: obj.field("objectID")?.asInt ?? 0),
        isApp: obj.field("isApplicationElement")?.asBool ?? false)
}

private func text(_ obj: Obj?) -> String {
    switch obj {
    case .str(let s): s
    case .int(let i): "\(i)"
    case .real(let f) where f.isFinite: plain(f)
    case .bool(let b): b ? "1" : "0"
    default: ""
    }
}

private func range(_ obj: Obj) -> NSRange? {
    guard obj.className == "NSValue", let location = obj.field("NS.rangeval.location")?.asInt, let length = obj.field("NS.rangeval.length")?.asInt,
        // NSNotFound comes as the largest number of 32 or of 64 bits.
        location >= 0, length >= 0, location < Int128(Int32.max), let length = Int(exactly: length)
    else { return nil }
    return NSRange(location: Int(location), length: length)
}

/// An element and its children, from its attributes, a dictionary by their numbers.
func element(_ object: ObjectRef?, _ attributes: Obj, depth: Int) -> (Element, [ObjectRef]) {
    var e = Element()
    (e.object, e.depth, e.enabled, e.visible) = (object, depth, true, true)
    var given: [Int: Obj] = [:]
    if case .dict(let entries) = attributes {
        for entry in entries {
            if let number = entry.key.asInt.flatMap({ Int(exactly: $0) }) { given[number] = entry.value }
        }
    }
    e.label = text(given[Attr.label])
    if e.label.isEmpty { e.label = text(given[Attr.attributedLabel]) }
    e.value = text(given[Attr.value] ?? given[Attr.rawValue])
    e.identifier = text(given[Attr.identifier])
    e.placeholder = text(given[Attr.placeholder])
    if case .rect(let frame) = given[Attr.frame] { e.frame = frame }
    if case .point(let point) = given[Attr.activationPoint] { e.activation = point }
    if let type = given[Attr.automationType]?.asInt { e.xcType = Int(truncatingIfNeeded: type) }
    if let is_ = given[Attr.isElement]?.asBool { e.isElement = is_ }
    if let is_ = given[Attr.visible]?.asBool { e.visible = is_ }
    if let is_ = given[Attr.isRemote]?.asBool { e.remote = is_ }
    e.selectedRange = given[Attr.selectedTextRange].flatMap(range)
    e.selectedText = text(given[Attr.selectedText])
    e.userInputLabels = given[Attr.userInputLabels]?.asArray?.compactMap { $0.asStr.flatMap { $0.isEmpty ? nil : $0 } } ?? []

    let traits = given[Attr.traits]?.asInt.map { UInt64(truncatingIfNeeded: $0) }
    e.traits = traits ?? 0
    // Where the attribute itself was not asked for, the traits say it.
    e.enabled = given[Attr.enabled]?.asBool ?? (e.traits & TraitBit.notEnabled == 0)
    e.selected = given[Attr.selected]?.asBool ?? (e.traits & TraitBit.selected != 0)
    e.focused = given[Attr.focused]?.asBool ?? (e.traits & TraitBit.isEditing != 0)
    // As `Attr.value` has it: buttons of a tab bar are "0" or "1", other buttons "1" when selected (parts of a segmented control).
    if traits != nil, given[Attr.value] == nil, e.value.isEmpty {
        if e.traits & TraitBit.tabButton != 0 {
            e.value = e.selected ? "1" : "0"
        } else if e.selected, e.traits & TraitBit.button != 0 {
            e.value = "1"
        }
    }
    // Some apps carry the value in the identifier (Calculator's display: "StandardInputView;value:144").
    if let mark = e.identifier.range(of: ";value:"), mark.lowerBound > e.identifier.startIndex {
        if e.value.isEmpty { e.value = String(e.identifier[mark.upperBound...]) }
        e.identifier = String(e.identifier[..<mark.lowerBound])
    }
    let children = given[Attr.navigationOrder]?.asArray ?? given[Attr.children]?.asArray ?? []
    return (e, children.compactMap(objectRef))
}

/// Deeper than this is a malformed tree or a circle.
private let maxDepth = 60

/// The elements under `root` and `root` itself in reading order, a parent before its children.
func assemble(_ root: ObjectRef, _ parsed: [ObjectRef.Key: (Element, [ObjectRef])]) -> [Element] {
    var (rest, all) = (parsed, [Element]())
    var stack: [(ObjectRef, parent: Int?, depth: Int)] = [(root, nil, 0)]
    while let (object, parent, depth) = stack.popLast() {
        // The same element can be listed under two parents: it is taken out at the first.
        guard depth <= maxDepth, let (element, children) = rest.removeValue(forKey: object.key) else { continue }
        var e = element
        (e.parent, e.depth) = (parent, depth)
        all.append(e)
        for child in children.reversed() { stack.append((child, all.count - 1, depth + 1)) }
    }
    return all
}
