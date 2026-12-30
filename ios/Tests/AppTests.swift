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
    @Test(arguments: [
        (nil, false, Setup.welcome), (nil, true, .done), ("test", true, .test), ("test", false, .pair), ("check", false, .check), ("done", false, .pair),
    ])
    func resumes(_ stored: String?, _ isPaired: Bool, _ step: Setup) {
        #expect(Setup.resumed(from: stored, isPaired: isPaired) == step)
    }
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
