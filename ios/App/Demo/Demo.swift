import UIKit

/// Every screen in every state without a phone behind it, for pictures and tests: launch the app with `-demo <name>`. The names
/// are those of ../design/mockups. The model and the views are the real ones; only what they ask the phone for is made up.
/// In a release build none of it exists.
#if DEBUG
enum Demo {
    static let name = UserDefaults.standard.string(forKey: "demo")
    static var isOn: Bool { name != nil }
    static func shows(_ other: String) -> Bool { name == other }

    @MainActor static var services: Services? { name.map(services) }

    /// The pages that are open, from Home on.
    static var path: [Route] {
        guard let name else { return [] }
        if name.hasPrefix("guide") { return name == "guide" ? [.guide] : [.guide, .add(assistant(in: name))] }
        if name.hasPrefix("test") { return [.test] }
        if name.hasPrefix("history") { return [.history] }
        let conversation = samples.first
        let call = { (index: Int) -> [Route] in
            guard let conversation, let data = try? Data(contentsOf: conversation.file) else { return [] }
            let calls = data.split(separator: 10).compactMap { Call($0, in: conversation.folder) }
            return [.history, .conversation(conversation), .call(calls[index])]
        }
        return switch name {
        case "voice": [.voice]
        case "conversation": conversation.map { [.history, .conversation($0)] } ?? []
        case "call": call(6)
        case "call-error": call(3)
        case "call-gone": call(7)
        case "settings-privacy": [.settings, .privacy]
        case "settings-licences": [.settings, .licences]
        case "licence": [.settings, .licences, .licence(.mobileDive)]
        case "licence-crates": [.settings, .licences, .licence(.crates)]
        case "settings", "settings-address", "pair-again": [.settings]
        case "settings-signins", "settings-signins-none": [.settings, .signIns]
        default: []
        }
    }

    /// The names of the mockups have it in small letters: `ob-try-claudecode`.
    private static func assistant(in name: String) -> Assistant {
        let words = name.split(separator: "-")
        return Assistant.allCases.first { words.contains(Substring($0.rawValue.lowercased().replacing(" ", with: ""))) } ?? .chatGPT
    }
    static var version: String? { name.map { $0 == "ob-welcome-old" ? "26.4" : "27.2" } }
    /// Nothing presses the button of the test here.
    static var isPressed: Bool { name?.hasSuffix("test-passed") == true }
    /// The closed question of a page is open.
    static var isAnswerOpen: Bool { name?.hasSuffix("-help") == true || name == "ob-dev-why" }
    /// The owner was sent to Settings.
    static var isAway: Bool { name?.contains("-waiting") == true }

    // MARK: what the phone would say

    @MainActor static func services(for name: String) -> Services {
        _ = samples // writes them in the language of this run
        let defaults = UserDefaults(suiteName: "demo")!
        defaults.removePersistentDomain(forName: "demo")
        let setup: Setup = switch name {
        case let name where name.hasPrefix("ob-welcome"): .welcome
        case let name where name.hasPrefix("ob-local"): .local
        case let name where name.hasPrefix("ob-dev"): .developer
        case let name where name.hasPrefix("ob-pair"): .pair
        case let name where name.hasPrefix("ob-vpn"): .vpn
        case let name where name.hasPrefix("ob-start") || name.hasPrefix("ob-test"): .start
        case "ob-connect", "home-finish": .connect
        case let name where name.hasPrefix("ob-connect-"): .add
        case let name where name.hasPrefix("ob-try"): .try
        default: .done
        }
        defaults.set(setup.rawValue, forKey: "setup")
        defaults.set(setup != .local, forKey: "offered")
        defaults.set(assistant(in: name).rawValue, forKey: "assistant")
        defaults.set(name == "home-finish", forKey: "setupLater")
        defaults.set(name == "home-paused", forKey: "paused")

        var secrets = Secrets.sample
        let isPaired = setup > .pair || name == "ob-pair-on"
        secrets.pairing = isPaired ? Data([1]) : nil
        let tunnel = DemoTunnel(name)
        return Services(
            secrets: secrets, save: { _ in }, defaults: defaults,
            isOpen: name != "home-mcp-off", setOpen: { _ in }, tunnel: tunnel,
            pair: { onOffer in
                let problems = ["ob-local-refused": "local-network", "ob-pair-local": "local-network", "ob-pair-stopped": "stopped"]
                if let why = problems[name] { throw Core.Failure(why: why) }
                if name != "ob-local-prompt" { onOffer() }
                try await Task.sleep(for: .seconds(3600))
                return Data()
            },
            cancelPairing: {},
            mountDeveloperImage: { _ in
                if ["home-download", "ob-start-download"].contains(name) { throw Core.Failure(why: "download") }
                if ["home-restart", "ob-start-restart"].contains(name) { throw Core.Failure(why: "restart-needed") }
                try await Task.sleep(for: .seconds(3600))
            },
            press: { _, _ in
                if name.hasSuffix("test-running") || name == "ob-test" { try? await Task.sleep(for: .seconds(3600)) }
                return name.hasSuffix("test-failed") ? "timeout" : nil
            },
            history: History(folder: ["home-empty", "home-finish"].contains(name) ? .temporaryDirectory.appending(path: "none")
                : name.hasPrefix("ob-try") ? firstFolder(isDone: name.hasSuffix("done")) : samplesFolder),
            wifi: { AsyncStream { $0.yield(!["ob-local-wifi", "ob-pair-wifi"].contains(name)) } },
            canPair: name != "ob-welcome-old",
            isDeveloperModeOn: { setup == .developer ? false : nil }
        )
    }

    /// Steps that only a tap leads to.
    @MainActor static func start(_ model: AppModel) {
        guard let name else { return }
        if ["ob-vpn-prompt", "ob-vpn-refused", "ob-vpn-other"].contains(name) { Task { try await Task.sleep(for: .milliseconds(300)); model.addVpn() } }
        if ["ob-local-prompt", "ob-local-refused", "ob-pair-waiting", "ob-pair-waiting-help", "ob-pair-local", "ob-pair-stopped"].contains(name) {
            Task { _ = await model.offer {} }
        }
    }

    // MARK: made up conversations

    private static let samplesFolder = URL.temporaryDirectory.appending(path: "demo-history", directoryHint: .isDirectory)

    private static func firstFolder(isDone: Bool) -> URL { .temporaryDirectory.appending(path: "demo-first-\(isDone)", directoryHint: .isDirectory) }

    private static let samples: [Conversation] = {
        try? FileManager.default.removeItem(at: samplesFolder)
        let isVietnamese = Locale.preferredLanguages.first?.hasPrefix("vi") == true
        let say = { (en: String, vi: String) in isVietnamese ? vi : en }
        let hour = 3600.0, day = 24 * hour, now = Date.now.timeIntervalSince1970
        let talks: [(why: String, client: String, ago: Double, calls: Int, failed: Int)] = [
            (say("Find a café that’s open now", "Tìm quán cà phê đang mở cửa"), "ChatGPT", 300, 12, 0),
            (say("Read the latest notifications", "Đọc các thông báo mới nhất"), "Claude Code", day, 6, 0),
            (say("Turn on dark mode", "Bật giao diện tối"), "ChatGPT", day + hour, 4, 1),
            (say("Look up train times to the airport for tomorrow morning", "Xem giờ tàu ra sân bay sáng mai"), "Codex", 2 * day, 19, 0),
            (say("Check the weather for Saturday", "Xem thời tiết thứ Bảy"), "ChatGPT", 3 * day, 5, 0),
            (say("Add milk to the shopping list", "Thêm sữa vào danh sách mua đồ"), "Claude Code", 7 * day, 8, 0),
            (say("Set an alarm for 6:30", "Đặt báo thức 6:30"), "ChatGPT", 8 * day, 5, 0),
        ]
        func write(_ calls: [[String: Any]], to folder: URL) {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let lines = calls.compactMap { try? JSONSerialization.data(withJSONObject: $0) }
            try? Data(lines.joined(separator: [10])).write(to: folder.appending(path: "calls.jsonl"))
        }
        for (index, talk) in talks.enumerated() where index > 0 {
            write((0..<talk.calls).map { call in
                ["at": now - talk.ago + Double(6 * call), "client": talk.client, "tool": "phone_touch", "args": ["action": "tap", "why": talk.why], "did": "Tapped", "text": "", "error": call < talk.failed, "ms": 1800]
            }, to: samplesFolder.appending(path: "\(Int(now - talk.ago))-\(index)"))
        }
        let search = say("Search", "Tìm kiếm"), open = say("Open now", "Đang mở cửa"), cafe = say("café", "cà phê"), maps = say("Maps", "Bản đồ")
        let onlyOpen = say("Only those that are open", "Chỉ lấy quán đang mở"), results = say("See the results", "Xem kết quả")
        let screen = say(
            "App: Maps · screen 402x874\n[0] \"café\" text field @201,37\n[1] \"Corner Café\" button @201,257\n[2] \"Green Bean\" button @201,295",
            "App: Bản đồ · screen 402x874\n[0] \"cà phê\" text field @201,37\n[1] \"Corner Café\" button @201,257\n[2] \"Green Bean\" button @201,295"
        )
        let steps: [(Double, String, [String: Any], String, String?, Bool, Int, String?)] = [
            (0, "phone_open", ["app": maps, "why": talks[0].why], "Opened \(maps)", nil, false, 2000, nil),
            (6, "phone_touch", ["action": "tap", "text": search, "why": say("Start a search", "Bắt đầu tìm")], "Tapped “\(search)”", nil, false, 1800, nil),
            (12, "phone_type", ["text": cafe, "why": say("Look for cafés nearby", "Tìm quán gần đây")], "Typed “\(cafe)”", nil, false, 5800, nil),
            (22, "phone_touch", ["action": "tap", "text": open, "why": onlyOpen], "Tapped “\(open)”", say("Couldn’t find “\(open)”, nothing was tapped.", "Không thấy “\(open)”, chưa bấm gì."), true, 700, nil),
            (27, "phone_touch", ["action": "scroll", "direction": "down", "why": say("Bring the filters into view", "Kéo tới phần bộ lọc")], "Scrolled", nil, false, 1500, nil),
            (33, "phone_touch", ["action": "tap", "text": open, "why": onlyOpen], "Tapped “\(open)”", nil, false, 1800, nil),
            (39, "phone_screenshot", ["why": results], "Took a screenshot", screen, false, 800, "1.png"),
            (45, "phone_screenshot", ["why": results], "Took a screenshot", screen, false, 800, "gone.png"),
        ]
        let folder = samplesFolder.appending(path: "\(Int(now - 300))-0")
        let calls = steps.map { at, tool, with, did, text, isFailed, took, picture in
            var call: [String: Any] = ["at": now - 300 + at, "client": "ChatGPT", "tool": tool, "args": with, "did": did, "text": text ?? screen, "error": isFailed, "ms": took]
            call["picture"] = picture
            return call
        }
        write(calls, to: folder)
        // At the first request there is the test of this app, and then what the AI did.
        let test: [String: Any] = ["at": now, "client": AddressCall.client, "tool": "phone_touch", "args": ["action": "tap"], "did": "Tapped", "text": "", "error": false, "ms": 900]
        for isDone in [false, true] {
            try? FileManager.default.removeItem(at: firstFolder(isDone: isDone))
            write([test], to: firstFolder(isDone: isDone).appending(path: "\(Int(now))-0"))
        }
        write(Array(calls.prefix(3)), to: firstFolder(isDone: true).appending(path: "\(Int(now))-1"))
        try? picture(cafe).write(to: folder.appending(path: "1.png"))
        return (try? FileManager.default.contentsOfDirectory(at: samplesFolder, includingPropertiesForKeys: nil))?
            .sorted { $0.lastPathComponent > $1.lastPathComponent }.compactMap(Conversation.init) ?? []
    }()

    /// A map, as the AI might see one.
    private static func picture(_ search: String) -> Data {
        UIGraphicsImageRenderer(size: CGSize(width: 402, height: 330)).pngData { context in
            UIColor(red: 0.91, green: 0.93, blue: 0.90, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 402, height: 330))
            UIColor.white.setStroke()
            for (from, to) in [((0, 240), (402, 110)), ((0, 60), (402, 300)), ((120, 0), (260, 330))] {
                let road = UIBezierPath()
                road.move(to: CGPoint(x: from.0, y: from.1))
                road.addLine(to: CGPoint(x: to.0, y: to.1))
                road.lineWidth = 12
                road.stroke()
            }
            UIColor.white.setFill()
            UIBezierPath(roundedRect: CGRect(x: 16, y: 18, width: 370, height: 36), cornerRadius: 18).fill()
            UIBezierPath(roundedRect: CGRect(x: 0, y: 230, width: 402, height: 120), cornerRadius: 18).fill()
            let text = { (words: String, y: Double) in
                (words as NSString).draw(at: CGPoint(x: 32, y: y), withAttributes: [.font: UIFont.systemFont(ofSize: 14), .foregroundColor: UIColor.darkGray])
            }
            text(search, 27)
            text("Corner Café", 250)
            text("Green Bean", 285)
        }
    }
}

private extension Secrets {
    static var sample: Secrets {
        let json = #"{"id":"4f7k2m9q4f7k2m9q4f7k","secret":"x","key":"demodemodemodemodemodemo4f7k2m9q"}"#
        return try! JSONDecoder().decode(Secrets.self, from: Data(json.utf8))
    }
}

/// Says what the tunnel would say in the state of this name.
@MainActor
final class DemoTunnel: TunnelControl {
    private let name: String
    var isShown = false
    var isOn = false
    var isNew: Bool { ["home-asking", "ob-vpn", "ob-vpn-help", "ob-vpn-prompt", "ob-vpn-refused"].contains(name) }
    private(set) var starts = 0
    /// What the tunnel answers in the end.
    var status = Status(relay: "ready", phone: "ready", calls: 12, network: "wifi")

    init(_ name: String) {
        self.name = name
        let ends = { (words: String...) in words.contains { name.hasSuffix($0) } }
        if ends("home-starting", "ob-start") { set(phone: "checking") }
        if ends("loading", "download", "restart", "ob-start-image") { set(phone: "developer-image-missing") }
        if ends("home-relay", "test-failed") { set(relay: "connecting") }
        if ends("home-offline") { set(relay: "connecting", network: "none") }
        if ends("home-wifi", "ob-start-wifi") { set(phone: "mobile-data", network: "mobile") }
        if ends("home-pair-again", "ob-start-pair") { set(phone: "pairing-rejected") }
        if ends("service") { set(phone: "pairing-service-not-found") }
        if name.hasPrefix("signin-ask") {
            let isSure = name == "signin-ask"
            status.asking = .init(name: isSure ? "Claude" : "Claude Code", host: isSure ? "claude.ai" : name.hasSuffix("local") ? "localhost" : "example.com", sure: isSure, numbers: ["41", "76", "93"])
        }
        if name.hasPrefix("settings-signins") { status.grants = [] }
        if name == "settings-signins" {
            let day = 86400.0, now = Date.now.timeIntervalSince1970
            status.grants = [
                .init(grant: "a", name: "Claude", host: "claude.ai", sure: true, since: now - 2 * day),
                .init(grant: "b", name: "Claude Code", host: "localhost", sure: false, since: now - 9 * day),
            ]
        }
    }

    private func set(relay: String = "ready", phone: String = "ready", network: String = "wifi") {
        status = Status(relay: relay, phone: phone, calls: 12, network: network)
    }

    func load() async {}
    func turnOff() async throws { isOn = false }
    func ask(_ what: String, with: String?) async -> Status? {
        if what == "tap" { status.asking = nil }
        if what == "remove" { status.grants?.removeAll { $0.grant == with } }
        return isOn ? status : nil
    }

    func turnOn() async throws {
        starts += 1
        switch name {
        case "home-asking", "ob-vpn-prompt": try await Task.sleep(for: .seconds(3600))
        case "home-vpn-refused", "ob-vpn-refused": throw Core.Failure(why: "vpn-refused")
        case "home-vpn", "ob-vpn-other": throw Core.Failure(why: "vpn")
        default: isOn = true
        }
    }
}
#else
enum Demo {
    static var isOn: Bool { false }
    static func shows(_ name: String) -> Bool { false }
    static var services: Services? { nil }
    static var path: [Route] { [] }
    static var version: String? { nil }
    static var isPressed: Bool { false }
    static var isAnswerOpen: Bool { false }
    static var isAway: Bool { false }
    static func start(_ model: AppModel) {}
}
#endif
