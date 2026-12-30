import Foundation
import PhoneAX
import PhoneBytes
import PhoneXPC
import Testing
@testable import PhoneCore

/// What the Rust core made of the same (`ios/core/examples/vectors_core.rs`).
private let vectors = try! JSON(reading: Data(contentsOf: Bundle.module.url(forResource: "core", withExtension: "json", subdirectory: "Vectors")!))

private func list(_ value: JSON) -> [JSON] { (value.value as! [Any]).map { JSON($0) } }

private func element(_ e: JSON) -> Element {
    var new = Element()
    if e["o"].value != nil {
        let o = list(e["o"])
        new.object = ObjectRef(pid: Int(o[0].uint!), id: o[1].uint!, isApp: o[2].bool!)
    }
    new.parent = e["up"].uint.map { Int($0) }
    if e["f"].value != nil {
        let f = list(e["f"]).map { $0.double! }
        new.frame = Frame(x: f[0], y: f[1], w: f[2], h: f[3])
    }
    (new.label, new.value, new.placeholder, new.identifier) = (e["l"].string!, e["v"].string!, e["p"].string!, e["i"].string!)
    (new.xcType, new.traits) = (Int(e["x"].uint!), e["t"].uint!)
    return new
}

@Test func tellsTheSameOfAScreen() throws {
    let all = list(vectors["screens"])
    #expect(all.count == 60)
    for (n, v) in all.enumerated() {
        var app = list(v["app"]).map(element)
        let over = list(v["over"]).map(element), web = Set(list(v["web"]).map { Int($0.uint!) })
        let screen = { Screen(app: app, over: over, web: web, dots: v["dots"].double!, isComplete: v["complete"].bool!) }
        let first = screen()
        #expect(Tools.told(first, v["note"].string!).same(v["told"].string!), "\(n)")
        #expect(first.items.count == Int(v["count"].uint!) && first.over == Int(v["above"].uint!), "\(n)")
        #expect(first.items.map { [$0.raw.x, $0.raw.y, $0.raw.w, $0.raw.h] } == list(v["raw"]).map { list($0).map { $0.double! } }, "\(n)")
        for asked in list(v["named"]).map(list) {
            do { #expect(try Tools.named(first, asked[0].string!) == asked[1].uint.map { Int($0) }, "\(n)") } catch let failure as Failure {
                // The screen comes after it, which was compared above.
                #expect(asked[1].string.map { failure.why.same($0 + Tools.told(first)) } == true, "\(n): \(failure.why)")
            }
        }
        // What moves by less than two points is the same.
        if let last = app.last?.frame { app[app.count - 1].frame = Frame(x: last.x + (n % 2 == 0 ? 1.5 : 2.5), y: last.y, w: last.w, h: last.h) }
        #expect(first.same(screen()) == v["same"].bool, "\(n)")
    }
}

@Test func saysTheSameOfACommand() {
    for v in list(vectors["describe"]).map(list) { #expect(Tools.describe(v[0].string!, v[1]).same(v[2].string!)) }
    for v in list(vectors["explain"]).map(list) { #expect(Tools.explain(v[0].string!).same(v[1].string!)) }
}

@Test func comparesTextTheSame() {
    for v in list(vectors["plain"]).map(list) {
        #expect(Tools.plain(v[0].string!).same(v[1].string!))
        #expect(App.plain(v[0].string!).same(v[2].string!), "\(App.plain(v[0].string!)) \(v[2].string!)")
    }
    #expect(Tools.plain("Bán") != Tools.plain("Bạn"))
}

@Test func movesAFingerTheSame() {
    for v in list(vectors["slides"]).map(list) {
        let a = list(v[0]).map { $0.double! }
        let way = slide(Point(x: a[0], y: a[1]), Point(x: a[2], y: a[3]), Int(a[4])).map { [$0.fingers[0].x, $0.fingers[0].y, Double($0.hold)] }
        #expect(way == list(v[1]).map { list($0).map { $0.double! } })
    }
    for v in list(vectors["points"]).map(list) {
        let at = upright(Point(x: v[0].double!, y: v[1].double!), (v[2].double!, v[3].double!), left: v[4].bool!)
        #expect(UInt64(at.x) == v[5].uint && UInt64(at.y) == v[6].uint)
    }
}

@Test func asksForAnAppTheSame() {
    let orders = list(vectors["launch"]).map { $0.string! }
    #expect(hex(App.launch("com.example.app", nil).encode()) == orders[0])
    #expect(hex(App.launch("com.apple.mobilesafari", "https://example.com/ệ").encode()) == orders[1])
}

@Test func findsAnAppByItsName() {
    let apps = ["Máy ảnh", "Ảnh", "Google", "Google Maps", "Điện thoại"].map { App(name: $0, id: "id.\(App.plain($0))", folder: "") }
    let one = { (name: String) -> String? in if case .one(let app) = App.choose(apps, name) { app.name } else { nil } }
    let several = { (name: String) -> [String]? in if case .names(let names) = App.choose(apps, name) { names } else { nil } }
    #expect(one("may anh") == "Máy ảnh" && one("google") == "Google" && one("maps") == "Google Maps" && one("dien thoai") == "Điện thoại")
    #expect(several("goo") == ["Google", "Google Maps"] && several("Zalo") == [] && several(" ") == [])
    #expect(one("id.google") == "Google" && one("ID.Google") == "Google")
}

@Test func takesFromTheListWhatHasAnIcon() {
    let app = { (more: [String: Any]) in App(["CFBundleIdentifier": "a.b", "CFBundleName": "B", "ApplicationType": "User", "Path": "/private/var/containers/Bundle/Application/12-34/B.app"].merging(more) { $1 }) }
    #expect(app([:])?.folder == "12-34" && app([:])?.name == "B" && app(["CFBundleDisplayName": "Bê"])?.name == "Bê" && app(["CFBundleDisplayName": ""])?.name == "B")
    #expect(app(["Path": "/Applications/Maps.app", "ApplicationType": "System"])?.folder == "Maps.app")
    #expect(app(["SBAppTags": ["hidden"]]) == nil && app(["IsAppClip": true]) == nil && app(["ApplicationType": "Internal"]) == nil && app(["Path": ""]) == nil)
}
