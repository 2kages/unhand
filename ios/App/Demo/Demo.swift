import UIKit

/// Every screen in every state without a phone behind it, for pictures and tests: launch the app with `-demo <name>`. The names
/// begin with the tab or the flow: `ctl-ready`, `his`, `conv`, `step`, `ai`, `talk`, `set`, `add`, `ask`, `ob-pair`. The model and the views are the real ones; only what they ask the phone for is made up.
/// In a release build none of it exists.
#if DEBUG
enum Demo {
    static let name = UserDefaults.standard.string(forKey: "demo")
    static var isOn: Bool { name != nil }
    static func shows(_ other: String) -> Bool { name == other }

    @MainActor static var services: Services? { name.map(services) }

    /// Where the app opens.
    static var tab: Tab {
        guard let name else { return .control }
        if ["his", "conv", "step"].contains(where: name.hasPrefix) { return .history }
        if ["ai", "talk", "add", "ask"].contains(where: name.hasPrefix) { return .ai }
        return name.hasPrefix("set") || name.hasPrefix("licence") ? .settings : .control
    }

    /// The pages that are open in that tab.
    static func path(_ tab: Tab) -> [Route] {
        guard let name, tab == Self.tab else { return [] }
        if name.hasPrefix("conv") || name.hasPrefix("step") { return samples.first.map { [.conversation($0)] } ?? [] }
        if name.hasPrefix("add") || name.hasPrefix("ask") { return [.add] }
        return switch name {
        case "talk", "talk-manual": [.talk]
        case "set-privacy": [.privacy]
        case "set-licences": [.licences]
        case "licence": [.licences, .licence(.mobileDive)]
        case "licence-crates": [.licences, .licence(.crates)]
        default: []
        }
    }

    /// The step of the conversation that is open.
    static var step: Int? { ["step": 6, "step-first": 1, "step-failed": 4][name ?? ""] }
    /// The AI whose sheet is open.
    static var user: String? { ["ai-chatgpt": "ChatGPT", "ai-leave": "ChatGPT", "ai-key": "Claude Code"][name ?? ""] }
    static var checks: Bool { name?.hasPrefix("ctl-check") == true }
    static var isKeyOpen: Bool { name?.contains("add") == true && name?.hasSuffix("-key") == true }

    /// The names have it in small letters: `ob-try-claude`.
    private static func assistant(in name: String) -> Assistant {
        let words = name.split(separator: "-")
        return Assistant.allCases.first { words.contains(Substring($0.rawValue.lowercased())) } ?? .chatGPT
    }
    static var version: String? { name.map { $0 == "ob-welcome-old" ? "26.4" : "27.2" } }
    /// Nothing presses the button of the test here.
    static var isPressed: Bool { ["ctl-checked", "ob-test-passed", "ob-test-next"].contains(name) }
    /// For a picture of a page that goes on by itself.
    static var stays: Bool { name == "ob-test-passed" }
    /// The sheet behind "?" is open.
    static var isAnswerOpen: Bool { name?.hasSuffix("-help") == true || name == "ob-dev-why" }
    /// The owner was sent to Settings.
    static var isAway: Bool { name?.contains("-waiting") == true }

    // MARK: what the phone would say

    @MainActor static func services(for name: String) -> Services {
        _ = samples // writes them in the language of this run
        let defaults = UserDefaults(suiteName: "demo")!
        defaults.removePersistentDomain(forName: "demo")
        let setup: Setup = switch name {
        case let name where name.hasPrefix("ob-welcome") || name == "ob-which": .welcome
        case let name where name.hasPrefix("ob-local"): .local
        case let name where name.hasPrefix("ob-dev"): .developer
        case let name where name.hasPrefix("ob-pair"): .pair
        case let name where name.hasPrefix("ob-vpn"): .vpn
        case let name where name.hasPrefix("ob-start") || name.hasPrefix("ob-test"): .start
        case let name where name.hasPrefix("ob-add") || name.hasPrefix("ob-ask") || name == "ctl-finish": .add
        case let name where name.hasPrefix("ob-try"): .try
        case let name where name.hasPrefix("ob-away"): .away
        default: .done
        }
        defaults.set(setup.rawValue, forKey: "setup")
        defaults.set(setup != .local && name != "ob-welcome-new", forKey: "offered")
        if !name.contains("find") { defaults.set(assistant(in: name).rawValue, forKey: "assistant") }
        defaults.set(name == "ctl-finish", forKey: "setupLater")
        defaults.set(name == "ctl-off", forKey: "paused")
        if name.hasPrefix("ctl-wifi-go") || name == "ob-away-back" { defaults.set("offered", forKey: "shortcut") }

        var secrets = Secrets.sample
        let isPaired = setup > .pair || name == "ob-pair-on"
        secrets.pairing = isPaired ? Data([1]) : nil
        if ["set-unlocks", "set-unlock-on", "set-unlock-stopped"].contains(name) {
            secrets.passcode = "0000"
            defaults.set(true, forKey: "unlocks")
        }
        let tunnel = DemoTunnel(name)
        return Services(
            secrets: secrets, save: { _ in }, defaults: defaults,
            isOpen: !["ctl-mcp-off", "ai-off"].contains(name), setOpen: { _ in }, keep: .day, setKeep: { _ in }, tunnel: tunnel,
            pair: { onOffer in
                let problems = ["ob-local-wifi": "no-wifi", "ob-local-refused": "local-network", "ob-pair-local": "local-network", "ob-pair-stopped": "stopped"]
                if let why = problems[name] { throw Core.Failure(why: why) }
                if !["ob-local", "ob-local-prompt"].contains(name) { onOffer() }
                try await Task.sleep(for: .seconds(3600))
                return Data()
            },
            cancelPairing: {},
            mountDeveloperImage: { _ in
                if ["ctl-download", "ob-start-download"].contains(name) { throw Core.Failure(why: "download") }
                if ["ctl-restart", "ob-start-restart"].contains(name) { throw Core.Failure(why: "restart-needed") }
                try await Task.sleep(for: .seconds(3600))
            },
            press: { _, _ in
                if ["ctl-checking", "ob-test"].contains(name) { try? await Task.sleep(for: .seconds(3600)) }
                return ["ctl-check-failed", "ob-test-failed"].contains(name) ? "timeout" : nil
            },
            history: History(folder: ["his-empty", "ctl-finish", "ai-none"].contains(name) ? .temporaryDirectory.appending(path: "none")
                : ["ob-try", "ob-add", "ob-ask"].contains(where: name.hasPrefix) ? firstFolder(isDone: name.hasSuffix("done")) : samplesFolder),
            reconnect: name.contains("wifi-") || name.contains("away") ? Reconnect(page: URL(string: "https://example.com")!, isInCall: { name.hasSuffix("call") }, hasMobileData: { name.contains("away") }) : nil,
            setNotice: { _ in },
            wifi: { AsyncStream { $0.yield(!["ob-local-wifi", "ob-pair-wifi"].contains(name)) } },
            canPair: name != "ob-welcome-old",
            isDeveloperModeOn: { setup == .developer ? false : nil },
            push: 0
        )
    }

    /// Steps that only a tap leads to.
    @MainActor static func start(_ model: AppModel) {
        guard let name else { return }
        if name.hasPrefix("ob-local") { model.reach(.local) }
        if ["ob-vpn-prompt", "ob-vpn-refused", "ob-vpn-other"].contains(name) { Task { try await Task.sleep(for: .milliseconds(300)); model.addVpn() } }
        if ["ob-pair-local", "ob-pair-stopped"].contains(name) {
            Task { _ = await model.offer {} }
        }
        // The owner has the address and goes to add an AI, or allows the one that asks.
        if ["add-done", "ob-add-done", "ctl-connected"].contains(name) {
            Task {
                while model.status == nil { try await Task.sleep(for: .milliseconds(100)) }
                await model.expect()
            }
        }
        guard name == "ask-waiting" else { return }
        Task {
            while model.signIn == nil { try await Task.sleep(for: .milliseconds(100)) }
            await model.answer(true)
        }
    }

    // MARK: made up conversations

    private static let samplesFolder = URL.temporaryDirectory.appending(path: "demo-history", directoryHint: .isDirectory)

    private static func firstFolder(isDone: Bool) -> URL { .temporaryDirectory.appending(path: "demo-first-\(isDone)", directoryHint: .isDirectory) }

    private static let samples: [Conversation] = {
        try? FileManager.default.removeItem(at: samplesFolder)
        let isVietnamese = Language.now == .vi
        let say = { (en: String, vi: String) in isVietnamese ? vi : en }
        let hour = 3600.0, day = 24 * hour, now = Date.now.timeIntervalSince1970
        let talks: [(why: String, client: String, ago: Double, calls: Int, failed: Int)] = [
            (say("Find a café that’s open now", "Tìm quán cà phê đang mở cửa"), "ChatGPT", 330, 7, 1),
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
        let search = say("Search Maps", "Tìm trên Bản đồ"), open = say("Open now", "Đang mở cửa"), cafe = say("café", "cà phê"), maps = say("Maps", "Bản đồ")
        let screen = say(
            "App: Maps · screen 402x874\n[0] \"café\" text field @201,37\n[1] \"Corner Café\" button @201,257\n[2] \"Green Bean\" button @201,295",
            "App: Bản đồ · screen 402x874\n[0] \"cà phê\" text field @201,37\n[1] \"Corner Café\" button @201,257\n[2] \"Green Bean\" button @201,295"
        )
        // The core calls a screenshot by the time it was taken.
        let pictures = [3.0, 39].map { "\(Int((now - 330 + $0) * 1000)).jpg" }
        let steps: [(Double, String, [String: Any], String, String?, Bool, Int, String?)] = [
            (0, "phone_open", ["app": maps, "why": talks[0].why], "Opened \(maps)", nil, false, 2000, nil),
            (3, "phone_screenshot", ["why": say("See what is on the screen", "Xem màn hình đang có gì")], "Took a screenshot", screen, false, 800, pictures[0]),
            (6, "phone_touch", ["action": "tap", "text": search, "why": say("Start a search", "Bắt đầu tìm")], "Tapped “\(search)”", nil, false, 1800, nil),
            (12, "phone_type", ["text": cafe, "why": say("Look for cafés nearby", "Tìm quán gần đây")], "Typed “\(cafe)”", nil, false, 5800, nil),
            (22, "phone_touch", ["action": "tap", "text": open, "why": say("Only those that are open", "Chỉ lấy quán đang mở")], "Tapped “\(open)”", say("Couldn’t find “\(open)”, nothing was tapped.", "Không thấy “\(open)”, chưa bấm gì."), true, 700, nil),
            (27, "phone_touch", ["action": "scroll", "direction": "down", "why": say("Bring the filters into view", "Kéo tới phần bộ lọc")], "Scrolled", nil, false, 1500, nil),
            (39, "phone_screenshot", ["why": say("See the results", "Xem kết quả")], "Took a screenshot", screen, false, 800, pictures[1]),
        ]
        let folder = samplesFolder.appending(path: "\(Int(now - 330))-0")
        let calls = steps.map { at, tool, with, did, text, isFailed, took, picture in
            var call: [String: Any] = ["at": now - 330 + at, "client": "ChatGPT", "tool": tool, "args": with, "did": did, "text": text ?? screen, "error": isFailed, "ms": took]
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
        if name != "conv-gone" {
            try? picture(search, isFound: false).write(to: folder.appending(path: pictures[0]))
            try? picture(cafe, isFound: true).write(to: folder.appending(path: pictures[1]))
        }
        return (try? FileManager.default.contentsOfDirectory(at: samplesFolder, includingPropertiesForKeys: nil))?
            .sorted { $0.lastPathComponent > $1.lastPathComponent }.compactMap(Conversation.init) ?? []
    }()

    /// A map, as the AI might see one.
    private static func picture(_ search: String, isFound: Bool) -> Data {
        let size = CGSize(width: 402, height: 870)
        return UIGraphicsImageRenderer(size: size).jpegData(withCompressionQuality: 0.8) { context in
            UIColor(red: 0.91, green: 0.93, blue: 0.90, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor.white.setStroke()
            for (from, to) in [((0, 420), (402, 270)), ((0, 330), (402, 640)), ((110, 0), (240, 870))] {
                let road = UIBezierPath()
                road.move(to: CGPoint(x: from.0, y: from.1))
                road.addLine(to: CGPoint(x: to.0, y: to.1))
                road.lineWidth = 18
                road.stroke()
            }
            let text = { (words: String, x: Double, y: Double, size: Double) in
                (words as NSString).draw(at: CGPoint(x: x, y: y), withAttributes: [.font: UIFont.systemFont(ofSize: size), .foregroundColor: UIColor.darkGray])
            }
            UIColor.white.setFill()
            UIBezierPath(roundedRect: CGRect(x: 18, y: 70, width: 366, height: 48), cornerRadius: 24).fill()
            text(search, 38, 85, 16)
            guard isFound else { return }
            UIColor.white.setFill() // drawing a text changed it
            UIBezierPath(roundedRect: CGRect(x: 0, y: 680, width: 402, height: 230), cornerRadius: 26).fill()
            for (index, place) in ["Corner Café", "Green Bean", "Bánh Mì 25"].enumerated() { text(place, 24, 704 + 48 * Double(index), 18) }
            UIColor.darkGray.setFill()
            for (x, y) in [(130, 250), (250, 400)] { UIBezierPath(ovalIn: CGRect(x: x, y: y, width: 24, height: 24)).fill() }
        }
    }
}

private extension Secrets {
    static var sample: Secrets {
        let json = #"{"id":"k7m2x9q4hd","secret":"x","key":"demodemodemo2m9q"}"#
        return try! JSONDecoder().decode(Secrets.self, from: Data(json.utf8))
    }
}

/// Says what the tunnel would say in the state of this name.
@MainActor
final class DemoTunnel: TunnelControl {
    private let name: String
    var isShown = false
    var isOn = false
    var isNew: Bool { ["ctl-asking", "ob-vpn", "ob-vpn-help", "ob-vpn-prompt", "ob-vpn-refused"].contains(name) }
    private(set) var starts = 0
    /// What the tunnel answers in the end.
    var status = Status(relay: "ready", phone: "ready", calls: 12, network: "wifi")

    init(_ name: String) {
        self.name = name
        let ends = { (words: String...) in words.contains { name.hasSuffix($0) } }
        if ends("ctl-starting", "ob-start") { set(phone: "checking") }
        if ends("loading", "download", "restart", "ob-start-image") { set(phone: "developer-image-missing") }
        if ends("relay", "check-failed", "test-failed") { set(relay: "connecting") }
        if ends("offline") { set(relay: "connecting", network: "none") }
        if ends("airplane") || name.hasPrefix("ctl-wifi") || name.hasPrefix("ob-start-wifi") { set(phone: "mobile-data", network: "mobile") }
        if ends("ctl-pair", "ob-start-pair") { set(phone: "pairing-rejected") }
        if ends("service") { set(phone: "pairing-service-not-found") }
        status.unlock = name == "set-unlock-stopped" ? "stopped" : nil
        status.grants = []
        if name.contains("ask") && name != "ctl-asking" {
            let (ai, host) = name.contains("computer") ? ("DeskHelper", "localhost") : name.contains("unknown") ? ("PhoneHelper", "phonehelper.app") : ("ChatGPT", "chatgpt.com")
            status.asking = .init(name: ai, host: host, sure: ai == "ChatGPT")
        } else if ["ai", "talk", "set", "his", "ctl"].contains(where: name.hasPrefix), !["ai-none", "ctl-finish"].contains(name) {
            status.grants = [.init(grant: "a", name: "ChatGPT", host: "chatgpt.com", sure: true, since: Date.now.timeIntervalSince1970 - 86400)]
        }
    }

    /// What the app has asked for.
    private(set) var heard: [String] = []
    private var asks = 0
    /// The owner went to add an AI, and here it comes at once.
    private var isComing = false

    private func set(relay: String = "ready", phone: String = "ready", network: String = "wifi") {
        status = Status(relay: relay, phone: phone, calls: 12, network: network)
    }

    func load() async {}
    func turnOff() async throws { isOn = false }
    func ask(_ what: String, with: String?) async -> Status? {
        guard isOn else { return nil }
        asks += 1
        heard.append(what)
        if name.hasSuffix("airplane"), asks > 1 { set(relay: "connecting", network: "none") }
        if name == "ask-late", asks > 2 { status.asking = nil }
        if name == "set-ask", asks < 6 { return Status(relay: "ready", phone: "ready", calls: 12, network: "wifi") } // time to open a sheet
        if what == "apps" { status.apps = with?.split(separator: ",").map(String.init).filter { name.contains("find-claude") ? $0.contains("claude") : $0.contains("openai") } }
        if what == "remove" { status.grants?.removeAll { $0.grant == with } }
        if what == "expect" { isComing = true } else if isComing {
            isComing = false
            letIn(.init(name: "ChatGPT", host: "chatgpt.com", sure: true))
        }
        guard ["allow", "deny"].contains(what), let asking = status.asking else { return status }
        status.asking = nil
        if what == "allow", name != "ask-waiting" { letIn(asking) }
        var answer = status
        answer.allowed = what == "allow"
        return answer
    }

    private func letIn(_ ai: Status.Asking) {
        status.grants?.insert(.init(grant: "b", name: ai.name, host: ai.host, sure: ai.sure, since: Date.now.timeIntervalSince1970), at: 0)
    }

    func turnOn() async throws {
        starts += 1
        switch name {
        case "ctl-asking", "ob-vpn-prompt": try await Task.sleep(for: .seconds(3600))
        case "ctl-vpn-refused", "ob-vpn-refused": throw Core.Failure(why: "vpn-refused")
        case "ctl-vpn", "ob-vpn-other": throw Core.Failure(why: "vpn")
        default: isOn = true
        }
    }
}
#else
enum Demo {
    static var isOn: Bool { false }
    static func shows(_ name: String) -> Bool { false }
    static var services: Services? { nil }
    static var tab: Tab { .control }
    static func path(_ tab: Tab) -> [Route] { [] }
    static var step: Int? { nil }
    static var user: String? { nil }
    static var checks: Bool { false }
    static var isKeyOpen: Bool { false }
    static var version: String? { nil }
    static var isPressed: Bool { false }
    static var stays: Bool { false }
    static var isAnswerOpen: Bool { false }
    static var isAway: Bool { false }
    static func start(_ model: AppModel) {}
}
#endif
