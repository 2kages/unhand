import Foundation
import Testing
import UIKit
@testable import PhoneConnector

/// What the owner reads in every state, without a phone behind it. The states are those of the demo.
@MainActor struct ConditionTests {
    private func model(_ state: String) async throws -> (AppModel, DemoTunnel) {
        let model = AppModel(Demo.services(for: state)), tunnel = try #require(model.services.tunnel as? DemoTunnel)
        return (model, tunnel)
    }

    /// Runs the model as the app does, until it says what is expected, or for three seconds.
    private func settle(_ model: AppModel, until isRight: () -> Bool) async {
        let run = Task { await model.run() }
        for _ in 0..<60 where !isRight() { try? await Task.sleep(for: .milliseconds(50)) }
        run.cancel()
    }

    @Test(arguments: [
        ("home-ready", Mark.live, Mark.live, "home.live.ios"),
        ("home-paused", .off, .off, "home.paused"),
        ("home-mcp-off", .live, .off, "home.closed"),
        ("home-asking", .busy, .off, "home.starting"),
        ("home-loading", .busy, .off, "home.starting"),
        ("home-relay", .live, .busy, "home.relay"),
        ("home-offline", .live, .busy, "home.offline"),
        ("home-wifi", .wait, .off, "home.action"),
        ("home-pair-again", .wait, .off, "home.action"),
        ("home-vpn", .fail, .off, "home.action"),
        ("home-download", .fail, .off, "home.action"),
        ("home-service", .fail, .off, "home.action"),
    ])
    func states(_ state: String, _ control: Mark, _ mcp: Mark, _ sentence: String) async throws {
        let (model, _) = try await model(state)
        await settle(model) { model.control.mark == control && model.mcp.mark == mcp && model.sentence.key == sentence }
        #expect(model.control.mark == control)
        #expect(model.mcp.mark == mcp)
        #expect(model.sentence.key == sentence)
    }

    /// iOS asks about the VPN after we have said what it is for, not before.
    @Test func vpnWaitsForTheOwner() async throws {
        let (model, tunnel) = try await model("ob-vpn")
        let run = Task { await model.run() }
        defer { run.cancel() }
        try await Task.sleep(for: .seconds(1.5))
        #expect(tunnel.starts == 0)
        model.addVpn()
        for _ in 0..<60 where tunnel.starts == 0 { try await Task.sleep(for: .milliseconds(50)) }
        #expect(tunnel.starts == 1)
    }

    /// Home, Siri and `run` may want one at the same moment.
    @Test func startsOneTunnel() async throws {
        let (model, tunnel) = try await model("home-ready")
        async let first: Void = model.talk()
        async let second: Void = model.talk()
        _ = try await (first, second)
        #expect(tunnel.starts == 1)
    }
}

struct SetupTests {
    /// Also with what older versions stored, where the test came last and `connect` was one step.
    @Test(arguments: [
        (nil, false, Setup.welcome), (nil, true, .done), ("test", true, .test), ("connect", true, .connect), ("voice", true, .voice), ("last", true, .last),
        ("try", true, .try), ("test", false, .pair), ("check", false, .check), ("done", false, .pair), ("something new", true, .done),
    ])
    func resumes(_ stored: String?, _ isPaired: Bool, _ step: Setup) {
        #expect(Setup.resumed(from: stored, isPaired: isPaired) == step)
    }

    private func steps(with assistant: Assistant) -> [Setup] {
        var steps = [Setup.welcome]
        while let last = steps.last, last != .done { steps.append(last.next(with: assistant)) }
        return steps
    }

    @Test func goesFromThePhoneToTheAI() {
        #expect(steps(with: .chatGPT) == [.welcome, .about, .check, .pair, .vpn, .start, .test, .connect, .add, .try, .voice, .last, .done])
        #expect(steps(with: .chatGPT).map(\.number) == [nil, nil, 1, 2, 3, 3, 3, 4, 4, 5, nil, nil, nil])
        for assistant in Assistant.allCases where assistant != .chatGPT { #expect(!steps(with: assistant).contains(.voice)) }
    }
}

struct AssistantTests {
    /// What the versions in the field have stored.
    @Test(arguments: [("ChatGPT", .chatGPT), ("Claude", .claude), ("Gemini", .gemini), (nil, .chatGPT), ("gone", .chatGPT)] as [(String?, Assistant)])
    @MainActor func readsTheStoredOne(_ stored: String?, _ assistant: Assistant) {
        let services = Demo.services(for: "home-ready")
        services.defaults.set(stored, forKey: "assistant")
        #expect(AppModel(services).assistant == assistant)
    }

    @Test func commands() {
        let address = "https://example.com/mcp/abc123"
        #expect(Assistant.claudeCode.command?(address) == "claude mcp add --transport http --scope user phone https://example.com/mcp/abc123")
        #expect(Assistant.codex.command?(address) == "codex mcp add phone --url https://example.com/mcp/abc123")
        for assistant in [Assistant.chatGPT, .claude, .gemini, .other] { #expect(assistant.command == nil) }
    }
}

/// What counts as the first request of an AI.
struct FirstRequestTests {
    private let folder = URL.temporaryDirectory.appending(path: "first-\(UUID())")

    private func write(_ name: String, _ calls: [(client: String, at: Double, isFailed: Bool)]) throws {
        let place = folder.appending(path: name)
        try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        let lines = try calls.map { call in
            try JSONSerialization.data(withJSONObject: ["at": call.at, "client": call.client, "tool": "phone_touch", "args": ["action": "tap", "why": "Test"], "did": "Tapped", "error": call.isFailed])
        }
        try Data(lines.joined(separator: [10])).write(to: place.appending(path: "calls.jsonl"))
        // The core writes a call when it was made.
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: calls.map(\.at).max() ?? 0)], ofItemAtPath: place.appending(path: "calls.jsonl").path)
    }

    @Test func isNotOurOwn() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let history = History(folder: folder)
        #expect(await history.latest(since: .distantPast)?.client == nil)
        try write("900-a", [(AddressCall.client, 900, false)])
        try write("901-b", [("Siri", 901, false)])
        try write("902-c", [("Codex", 902, true)])
        #expect(await history.latest(since: .distantPast)?.client == nil)

        // An old conversation that goes on, and a newer one that has ended.
        try write("100-d", [("ChatGPT", 100, false), ("ChatGPT", 910, false), ("ChatGPT", 911, false), ("ChatGPT", 912, true), ("ChatGPT", 913, false)])
        try write("500-e", [("Claude", 500, false)])
        let all = try #require(await history.latest(since: .distantPast))
        #expect(all.client == "ChatGPT")
        #expect(all.calls.map(\.at.timeIntervalSince1970) == [910, 911, 913])
        let late = try #require(await history.latest(since: Date(timeIntervalSince1970: 911)))
        #expect(late.calls.map(\.at.timeIntervalSince1970) == [911, 913])
        #expect(await history.latest(since: Date(timeIntervalSince1970: 914))?.client == nil)
    }

    /// iOS made this name out of the app's own before `AddressCall` gave it.
    @Test func hasOneName() { #expect(Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String == AddressCall.client) }
}

struct CallTitleTests {
    private func title(_ tool: String, _ with: [String: Any], _ did: String) -> String { CallTitle.of(tool, with, did: did) }

    /// The app runs in English here. Calls from before it did are in Vietnamese.
    @Test func wordsOldAndNewCalls() {
        #expect(title("phone_touch", ["action": "tap"], "Bấm “Tìm kiếm”") == "Tapped “Tìm kiếm”")
        #expect(title("phone_touch", ["action": "tap"], "Tapped “Say “hi””") == "Tapped “Say “hi””")
        #expect(title("phone_touch", ["action": "tap"], "Tapped") == "Tapped")
        #expect(title("phone_touch", ["action": "scroll", "times": 3], "Cuộn 3 lần") == "Scrolled × 3")
        #expect(title("phone_open", ["url": "https://example.com/a"], "Mở example.com") == "Opened example.com")
        #expect(title("phone_button", ["button": "home"], "Về màn hình chính") == "Went to the Home Screen")
        #expect(title("phone_new", [:], "Something new") == "Something new")
    }
}

struct AppTests {
    /// Every string of the app in the other language, plurals too: they once came in English.
    @Test func vietnameseIsWhole() throws {
        let folder = try #require(Bundle.main.path(forResource: "vi", ofType: "lproj")), vietnamese = try #require(Bundle(path: folder))
        #expect(String(format: vietnamese.localizedString(forKey: "history.deleteAll.body", value: nil, table: nil), locale: Locale(identifier: "vi"), 3).hasPrefix("3 cuộc"))
        let plurals = { (language: String) in Bundle.main.path(forResource: "Localizable", ofType: "stringsdict", inDirectory: nil, forLocalization: language).flatMap(NSDictionary.init(contentsOfFile:))?.allKeys as? [String] ?? [] }
        #expect(Set(plurals("en")) == Set(plurals("vi")))
        #expect(!plurals("vi").isEmpty)
    }

    @Test func relayHearsTheVersion() {
        let account = Secrets().account
        #expect((account["version"] as? String)?.firstMatch(of: /^\d+\.\d+\+[\d.]+$/) != nil)
        #expect(account["relay"] as? String == "wss://" + Shared.relayHost)
    }

    /// The secrets of the versions in the field have to stay readable.
    @Test func readsStoredSecrets() throws {
        let secrets = try JSONDecoder().decode(Secrets.self, from: Data(#"{"id":"a","secret":"b","key":"c","pairing":"AQ=="}"#.utf8))
        #expect(secrets.pairing == Data([1]))
        #expect(secrets.address == "https://\(Shared.relayHost)/mcp/ac")
    }

    @Test func fontsAreThere() {
        for name in ["Geist-Regular", "Geist-Medium", "Geist-SemiBold", "GeistMono-Regular", "GeistMono-Medium"] { #expect(UIFont(name: name, size: 16) != nil) }
    }

    /// App Store Connect refuses an app for iPad that is only upright.
    @Test func isForIPhoneOnly() {
        #expect(Bundle.main.object(forInfoDictionaryKey: "UIDeviceFamily") as? [Int] == [1])
    }

    @Test func licencesAreThere() {
        #expect(Licence.mobileDive.text.contains("Copyright 2026 PallavAg"))
        for licence in Licence.allCases { #expect(licence.text.count > 500, "\(licence)") }
    }

    @Test func answerWithoutTheScreen() {
        #expect(AddressCall.reason(in: "ERROR: It did not work.\nApp: Maps") == "It did not work.")
    }
}
