import Foundation
import Testing
@testable import PhoneAX

// Ported from iphone-control, the tests in crates/ictl-ax/src/tree.rs and node.rs that are about what our core uses.

private func made(_ entries: KeyValuePairs<Int, Obj>) -> Element {
    element(nil, .dict(entries.map { Obj.Entry(key: .int(Int128($0)), value: $1) }), depth: 0).0
}
private func bits(_ traits: UInt64...) -> Obj { .int(Int128(traits.reduce(0, |))) }

struct TreeTests {
    /// Its parent need not say of it that it is an app, as it does itself.
    @Test func aChildIsFoundWhateverItsParentSaysItIs() {
        func ref(_ id: UInt64, _ isApp: Bool) -> ObjectRef { ObjectRef(pid: 10, id: id, isApp: isApp) }
        func entry(_ object: ObjectRef, _ label: String, _ children: [ObjectRef]) -> (ObjectRef.Key, (Element, [ObjectRef])) {
            var e = Element()
            (e.object, e.label) = (object, label)
            return (object.key, (e, children))
        }
        let all = assemble(ref(1, true), Dictionary(uniqueKeysWithValues: [
            entry(ref(1, true), "app", [ref(2, false)]), entry(ref(2, true), "listed as an app", [ref(3, false)]), entry(ref(3, false), "its child", []),
        ]))
        #expect(all.map(\.label) == ["app", "listed as an app", "its child"])
        #expect(all[1].object == ref(2, true))
    }

    @Test func aCircleOfElementsEnds() {
        func ref(_ id: UInt64) -> ObjectRef { ObjectRef(pid: 1, id: id, isApp: false) }
        let all = assemble(ref(1), [ref(1).key: (Element(), [ref(2), ref(3)]), ref(2).key: (Element(), [ref(1), ref(3)]), ref(3).key: (Element(), [ref(3)])])
        #expect(all.map(\.parent) == [nil, 0, 1])
        #expect(all.map(\.depth) == [0, 1, 2])
    }

    @Test func aValueInTheIdentifierIsSplitOff() {
        let e = made([Attr.identifier: .str("StandardInputView;value:144")])
        #expect(e.identifier == "StandardInputView" && e.value == "144")
    }

    @Test func theSelectionAndTheNamesForTheVoice() {
        func range(_ location: Int128, _ length: Int128) -> Obj {
            .object("NSValue", [.init(name: "NS.rangeval.location", value: .int(location)), .init(name: "NS.rangeval.length", value: .int(length))])
        }
        let e = made([Attr.selectedTextRange: range(0, 5), Attr.selectedText: .str("Wi-Fi"), Attr.userInputLabels: .array([.str("space"), .str("")])])
        #expect(e.selectedRange == NSRange(location: 0, length: 5) && e.selectedText == "Wi-Fi" && e.userInputLabels == ["space"])
        #expect(made([Attr.selectedTextRange: range(2147483647, 0)]).selectedRange == nil)
    }

    @Test func traitsSayWhatWasNotAskedFor() {
        let off = made([Attr.traits: bits(TraitBit.button, TraitBit.notEnabled, TraitBit.selected)])
        #expect(!off.enabled && off.selected && !off.focused && off.visible)
        let search = made([Attr.traits: bits(TraitBit.searchField, TraitBit.textField, TraitBit.isEditing)])
        #expect(search.enabled && !search.selected && search.focused)
        let told = made([
            Attr.traits: bits(TraitBit.notEnabled, TraitBit.selected, TraitBit.isEditing), Attr.enabled: .bool(true), Attr.selected: .bool(false),
            Attr.focused: .bool(false), Attr.visible: .bool(false),
        ])
        #expect(told.enabled && !told.selected && !told.focused && !told.visible)
    }

    @Test func whereTheValueComesFrom() {
        let (tab, on) = (TraitBit.button | TraitBit.tabButton, TraitBit.selected)
        #expect(made([Attr.rawValue: .str("On")]).value == "On")
        #expect(made([Attr.rawValue: .int(1)]).value == "1")
        #expect(made([Attr.value: .str("formatted"), Attr.rawValue: .str("raw")]).value == "formatted")
        #expect(made([Attr.value: .str(""), Attr.rawValue: .str("raw")]).value == "")
        #expect(made([Attr.rawValue: .real(.nan)]).value == "") // labels of a date picker, iOS 27.3
        #expect(made([Attr.traits: bits(tab)]).value == "0")
        #expect(made([Attr.traits: bits(tab, on)]).value == "1")
        #expect(made([Attr.traits: bits(TraitBit.button, on), Attr.rawValue: .str("")]).value == "1") // a part of a segmented control
        #expect(made([Attr.traits: bits(on)]).value == "") // a row with a tick
        #expect(made([Attr.traits: bits(tab, on), Attr.rawValue: .str("custom")]).value == "custom")
        #expect(made([Attr.traits: bits(tab, on), Attr.value: .str("")]).value == "")
    }

    /// What makes the phone go to the app once more for each element.
    @Test func aWalkAsksForNothingSlow() {
        for slow in [Attr.navigationOrder, Attr.enabled, Attr.focused, Attr.visible, Attr.value] { #expect(!Attr.walk.contains(slow)) }
        #expect(Attr.walk.contains(Attr.rawValue) && Attr.walk.contains(Attr.traits))
    }
}

struct NodeTests {
    private func el(_ pid: Int, _ parent: Int?, _ label: String, _ type: Int, _ frame: (Double, Double, Double, Double), _ traits: UInt64 = 0) -> Element {
        var e = Element()
        e.object = ObjectRef(pid: pid, id: 1, isApp: parent == nil)
        (e.parent, e.label, e.xcType, e.traits) = (parent, label, type, traits)
        e.frame = Frame(x: frame.0, y: frame.1, w: frame.2, h: frame.3)
        return e
    }
    private let screen = (0.0, 0.0, 430.0, 932.0)
    private func frame(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> Frame { Frame(x: x, y: y, w: w, h: h) }

    @Test func anotherProcessIsPlacedByItsHostOrLeftOut() {
        let places = Node.place([
            el(10, nil, "主屏", 2, screen), el(10, 0, "", 1, (27, 81, 179, 203), TraitBit.remoteHost), el(77, 1, "上海市", 48, (19, 19, 52, 13)),
            el(10, 0, "时钟", 44, (228, 402, 72, 95)), el(88, 0, "今天无日程", 48, (19, 97, 85, 21)),
        ], keyboard: [], web: [])
        #expect(places[2] == frame(46, 100, 52, 13))
        #expect(places[3] == frame(228, 402, 72, 95))
        #expect(places[4] == nil)
    }

    @Test func severalHostsOfOneProcessEachPlaceTheirOwn() {
        let host = TraitBit.remoteHost
        let places = Node.place([
            el(10, nil, "主屏", 2, screen), el(10, 0, "", 1, (20, 80, 180, 200), host), el(77, 1, "容器1", 1, (5, 5, 100, 80)),
            el(77, 2, "北京", 48, (10, 20, 40, 20)), el(10, 0, "", 1, (220, 300, 180, 200), host), el(77, 4, "深圳", 48, (15, 25, 40, 20)),
        ], keyboard: [], web: [])
        #expect(places[3] == frame(30, 100, 40, 20))
        #expect(places[5] == frame(235, 325, 40, 20))
    }

    @Test func aPageIsPlacedAsItComesAndAKeyboardIsKept() {
        let all = [
            el(10, nil, "Safari", 2, screen), el(20, 0, "This domain is for use", 48, (20, 300, 200, 40)), el(30, 0, "Widget", 48, (20, 500, 200, 40)),
            el(30, 2, "In it", 48, (20, 500, 20, 40)), el(40, 0, "q", 20, (0, 600, 40, 50)),
        ]
        #expect(Node.place(all, keyboard: [40], web: [20]) == [frame(0, 0, 430, 932), frame(20, 300, 200, 40), nil, nil, frame(0, 0, 0, 0)])
    }

    @Test func withoutATypeTheTraitsTell() {
        #expect(Node.kind(el(1, 0, "x", 0, screen, TraitBit.button)) == "Button")
        #expect(Node.kind(el(1, 0, "x", 0, screen, TraitBit.switch | TraitBit.button)) == "Switch")
        #expect(Node.kind(el(1, 0, "x", 48, screen, TraitBit.switch | TraitBit.button)) == "StaticText")
    }

    @Test func thePasscodeFieldReadsAsSecure() {
        func kind(_ value: String, _ label: String = "", type: Int = 49, _ traits: UInt64 = 0) -> String {
            var e = el(1, 0, label, type, screen, traits)
            e.value = value
            return Node.kind(e)
        }
        for value in [
            "共6位数，已输入0位", "6-digit passcode, 2 entered", "0 of 6 values entered", "0 valeur saisie sur 6", "0 von 6 Werten eingegeben",
            "0 de 6 valores introducidos", "6 中 3",
        ] { #expect(kind(value) == "SecureTextField", "\(value)") }
        #expect(kind("2 / 8", "Passcode field") == "SecureTextField")
        #expect(kind("共6位数，已输入1位", type: 0, TraitBit.textField) == "SecureTextField")
        for value in ["2 / 8", "2 杯咖啡 3 份", "0 0", "1 2 3", "hello", "6:00", "2/4", "1.6", "4-6", "06:04"] {
            #expect(kind(value) == "TextField", "\(value)")
        }
    }
}
