import Foundation
import Testing
import UIKit
@testable import Unhand

/// What the owner reads in every state, without a phone behind it. The states are those of the demo.
@Suite(.serialized) @MainActor struct ConditionTests {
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
        ("ctl-ready", Mark.live, Mark.live, "home.live.ios"),
        ("ctl-off", .off, .off, "home.cannot"),
        ("ctl-mcp-off", .live, .off, "home.cannot"),
        ("ctl-asking", .busy, .off, "home.notYet"),
        ("ctl-loading", .busy, .off, "home.notYet"),
        ("ctl-relay", .live, .busy, "home.notYet"),
        ("ctl-offline", .live, .busy, "home.notYet"),
        ("ctl-airplane", .live, .busy, "home.notYet"),
        ("ctl-wifi", .wait, .off, "home.cannot"),
        ("ctl-pair", .wait, .off, "home.cannot"),
        ("ctl-restart", .wait, .off, "home.cannot"),
        ("ctl-vpn", .fail, .off, "home.cannot"),
        ("ctl-download", .fail, .off, "home.cannot"),
        ("ctl-service", .fail, .off, "home.cannot"),
    ])
    func states(_ state: String, _ control: Mark, _ mcp: Mark, _ sentence: String) async throws {
        let (model, _) = try await model(state)
        await settle(model) { model.control.mark == control && model.mcp.mark == mcp && model.sentence.key == sentence }
        #expect(model.control.mark == control)
        #expect(model.mcp.mark == mcp)
        #expect(model.sentence.key == sentence)
    }

    /// What is broken has its own name, and a button only if a tap helps.
    @Test(arguments: [
        ("vpn-refused", "fail.vpnRefused", .retry), ("vpn", "fail.vpn", .retry), ("download", "fail.download", .retry), ("restart-needed", "fail.restart", nil),
        ("mobile-data", "control.wifi", nil), ("pairing-rejected", "control.pairAgain", .pairAgain), ("pairing-service-not-found", "control.unreachable", .retry),
    ] as [(String, String, Condition.Fix?)])
    func namesWhatIsBroken(_ why: String, _ title: String, _ fix: Condition.Fix?) {
        let fault = Condition.fault(why)
        #expect(fault.title.key == title && fault.fix == fix)
        #expect(fault.detail?.isEmpty == false)
    }

    /// AIs may open the locked phone only after the owner has saved the passcode in this very app.
    @Test func unlocksOnlyForThoseWhoAgreed() async throws {
        var services = Demo.services(for: "set"), saved: [Secrets] = []
        services.save = { saved.append($0) }
        #expect(AppModel(services).unlocking == .off && saved.isEmpty)

        // The app doesn't know that the owner agreed, but the Keychain has a passcode.
        services.secrets.passcode = "1234"
        let new = AppModel(services)
        #expect(new.unlocking == .off && new.isPaired)
        #expect(saved.count == 1 && saved.first?.passcode == nil && saved.first?.pairing != nil)

        await new.setPasscode("123456")
        #expect(new.unlocking == .on && saved.last?.passcode == "123456")
        services.secrets = new.secrets
        #expect(AppModel(services).unlocking == .on, "the next start")
        await new.setPasscode(nil)
        #expect(new.unlocking == .off && saved.last?.passcode == nil)
        services.secrets = new.secrets
        #expect(AppModel(services).unlocking == .off)
    }

    @Test func stopsUntilThePasscodeIsSavedAgain() async throws {
        let (model, tunnel) = try await model("set-unlock-stopped")
        await settle(model) { model.unlocking == .stopped }
        #expect(model.unlocking == .stopped)
        tunnel.status.unlock = "ready"
        await model.setPasscode("123456")
        #expect(model.unlocking == .on && tunnel.heard.last == "passcode")
        #expect(await model.holdBack() && tunnel.heard.last == "private")
    }

    /// The core looks for the words that stand on the button, in the language of the app.
    @Test(arguments: [(Language.en, "Test button"), (.vi, "Nút thử")])
    func testLooksForItsButton(_ language: Language, _ words: String) async {
        let before = UserDefaults.standard.object(forKey: "AppleLanguages"), old = Language.now
        defer {
            Language.choose(old)
            UserDefaults.standard.set(before, forKey: "AppleLanguages")
        }
        Language.choose(language)
        var services = Demo.services(for: "ob-start"), asked: [String] = []
        services.press = { word, _ in
            asked.append(word)
            return nil
        }
        await SelfTest(AppModel(services)).run()
        #expect(asked == [words] && say(.testTargetIos) == words)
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

    /// The Keychain outlives a deleted app, what the app remembered and its VPN don't.
    @Test func startsAnewWhenInstalledAgain() async throws {
        var services = Demo.services(for: "ctl-ready"), saved: [Secrets] = []
        for key in ["setup", "paused"] { services.defaults.removeObject(forKey: key) }
        services.save = { saved.append($0) }
        let address = services.secrets.address, tunnel = try #require(services.tunnel as? DemoTunnel), model = AppModel(services)
        #expect(model.setup == .welcome && !model.isPaired)
        #expect(saved.count == 1 && saved.first?.pairing == nil && saved.first?.address == address, "the AIs keep their address")
        let run = Task { await model.run() }
        defer { run.cancel() }
        try await Task.sleep(for: .seconds(1.5))
        #expect(tunnel.starts == 0)
    }

    /// Every version has stored `paused` at the end of pairing, also those without steps.
    @Test(arguments: [false, true]) func staysPairedAfterAnUpdate(_ isPaused: Bool) {
        var services = Demo.services(for: "ctl-ready"), saved: [Secrets] = []
        services.defaults.removeObject(forKey: "setup")
        services.defaults.set(isPaused, forKey: "paused")
        services.save = { saved.append($0) }
        let model = AppModel(services)
        #expect(model.setup == .done && model.isPaired && saved.isEmpty)
    }

    /// A new address keeps out every AI that had the old one.
    @Test func keepsAisOut() async throws {
        let (model, _) = try await model("ai")
        let address = model.secrets.address, history = await model.services.history.all()
        #expect(Set(User.all(history, cut: model.cut).map(\.name)).isSuperset(of: ["ChatGPT", "Claude Code", "Codex"]))
        await model.changeAddress()
        #expect(model.secrets.address != address && User.all(history, cut: model.cut).isEmpty)
        #expect(User.all(history, cut: AppModel(model.services).cut).isEmpty, "the next start")
    }

    /// Only what is older than the owner wants goes, and the steps stay.
    @Test func deletesOldScreenshots() async throws {
        let folder = URL.temporaryDirectory.appending(path: "keep-\(UUID())"), talk = folder.appending(path: "1-a")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: talk, withIntermediateDirectories: true)
        let taken = { (days: Double) in "\(Int((Date.now.timeIntervalSince1970 - days * 86400) * 1000)).jpg" }
        let (new, old, older) = (taken(0.5), taken(3), taken(10))
        for name in [new, old, older, "calls.jsonl"] { try Data([1]).write(to: talk.appending(path: name)) }
        let left = { Set(try FileManager.default.contentsOfDirectory(atPath: talk.path)) }
        var services = Demo.services(for: "ctl-ready")
        services.history = History(folder: folder)
        var stored: Keep?
        services.setKeep = { stored = $0 }
        let model = AppModel(services)
        #expect(model.keep == .day)
        await model.keep(Keep(hours: 7 * 24))
        #expect(try left() == [new, old, "calls.jsonl"])
        await model.keep(.day)
        #expect(try left() == [new, "calls.jsonl"])
        await model.keep(Keep(hours: 11))
        #expect(try left() == ["calls.jsonl"])
        #expect(stored == Keep(hours: 11))
    }

    /// On mobile data the app offers the shortcut, and runs it by itself once it has worked. Never during a call unasked.
    @Test func reconnectsOnMobileData() async throws {
        var services = Demo.services(for: "ctl-wifi"), opened: [URL] = [], isInCall = false, notices: [[String]?] = []
        let page = URL(string: "https://example.com")!, end = { (word: String) in URL(string: "\(Reconnect.scheme)://\(word)")! }
        services.reconnect = Reconnect(page: page, open: { opened.append($0) }, isInCall: { isInCall })
        services.setNotice = { notices.append($0) }
        services.reconnectTime = 0.1
        let model = AppModel(services)
        await settle(model) { model.control.mark == .wait }
        #expect(model.control.fix == .addShortcut && opened.isEmpty)
        model.addShortcut()
        #expect(model.control.fix == .reconnect && opened == [page])
        // It is not there: Shortcuts doesn't come back, or says so.
        model.reconnect()
        #expect(model.control.fix == .reconnect && opened.last == Reconnect.run)
        await settle(model) { model.shortcut == .missing }
        #expect(model.control.fix == .addShortcut)
        model.addShortcut()
        model.opened(end("failed"))
        #expect(model.control.fix == .addShortcut)
        model.addShortcut()
        isInCall = true
        opened = []
        model.reconnect()
        #expect(opened.isEmpty && model.asksAboutCall)
        model.reconnect(isAgreed: true)
        #expect(opened == [Reconnect.run])
        model.opened(end("done"))
        #expect(model.shortcut == .works && notices.last??.count == 2)

        // The next time the app is opened it does so alone, once.
        opened = []
        let next = AppModel(services)
        await settle(next) { !opened.isEmpty }
        #expect(opened.isEmpty, "not during a call")
        isInCall = false
        await settle(next) { opened.count > 1 }
        #expect(opened == [Reconnect.run])
        next.opened(URL(string: "https://example.com/failed")!)
        #expect(next.shortcut == .works)
    }

    /// The setup ends with the shortcut where it is of use: the build has one, the iPhone has mobile data, and it hasn't run yet.
    @Test func offersTheShortcutInTheSetup() {
        var services = Demo.services(for: "ob-away"), hasMobileData = true
        services.reconnect = Reconnect(page: URL(string: "https://example.com")!, open: { _ in }, isInCall: { false }, hasMobileData: { hasMobileData })
        let model = AppModel(services)
        #expect(model.setup == .away && !model.isNeedless(.away))
        model.addShortcut()
        #expect(model.shortcut == .offered && !model.isNeedless(.away))
        hasMobileData = false
        #expect(model.isNeedless(.away))
        hasMobileData = true
        model.opened(URL(string: "\(Reconnect.scheme)://done")!)
        #expect(model.isNeedless(.away))
        services.reconnect = nil
        #expect(AppModel(services).isNeedless(.away))
    }

    /// Any time reads well, and those that can be chosen hold the usual ones.
    @Test func namesHowLongScreenshotsStay() {
        #expect([1, 11, 24, 47, 48, 90 * 24].map { String(localized: Keep(hours: $0).name) } == ["1 hour", "11 hours", "24 hours", "47 hours", "2 days", "90 days"])
        #expect(Set(Keep.usual).isSubset(of: Keep.all) && Set(Keep.all).count == Keep.all.count)
    }

    /// The app speaks another language at once.
    @Test func changesItsLanguage() {
        let before = UserDefaults.standard.object(forKey: "AppleLanguages"), language = Language.now
        defer {
            Language.choose(language)
            UserDefaults.standard.set(before, forKey: "AppleLanguages")
        }
        Language.choose(.vi)
        #expect(say(.homeControl) == "Cho phép điều khiển" && say(.historySteps(n: 3)) == "3 bước")
        Language.choose(.en)
        #expect(say(.homeControl) == "Allow control")
    }

    /// Light until the owner chooses, also on a phone that is dark.
    @Test func isLightAtFirst() throws {
        let name = "look-\(UUID())", defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(Look.stored(in: defaults) == .light && Look.light.style == .light)
        defaults.set("system", forKey: Look.key)
        #expect(Look.stored(in: defaults) == .system && Look.system.style == .unspecified)
        defaults.set("dark", forKey: Look.key)
        #expect(Look.stored(in: defaults) == .dark)
    }

    /// The pictures of Settings are in the language of the phone, whatever the app speaks.
    @Test(arguments: [
        (["en-US"], true, ["vi", "en-US"], .en), (["vi-VN", "en"], true, ["en"], .vi), (["fr-FR", "en"], false, ["fr-FR"], nil),
        (nil, false, ["vi-VN"], .vi), (nil, true, ["vi"], nil),
    ] as [([String]?, Bool, [String], Language?)])
    func knowsTheLanguageOfThePhone(_ global: [String]?, _ isChosenHere: Bool, _ preferred: [String], _ language: Language?) {
        #expect(Language.ofPhone(global: global, isChosenHere: isChosenHere, preferred: preferred) == language)
    }

    /// What the core says (`status` in core/src/relay.rs), also the one of an older tunnel that is still running.
    @Test func readsTheStatusOfTheCore() throws {
        let read = { (json: String) in try JSONDecoder().decode(Status.self, from: Data(json.utf8)) }
        let now = try read(#"{"relay":"ready","phone":"ready","calls":3,"hellos":1,"network":"wifi","unlock":"ready"}"#)
        #expect(now.calls == 3 && now.hellos == 1 && now.unlock == "ready")
        let old = try read(#"{"relay":"ready","phone":"ready","calls":0,"network":"wifi"}"#)
        #expect(old.hellos == nil && old.unlock == nil)
    }

    /// Home, Siri and `run` may want one at the same moment.
    @Test func startsOneTunnel() async throws {
        let (model, tunnel) = try await model("ctl-ready")
        async let first: Void = model.talk()
        async let second: Void = model.talk()
        _ = try await (first, second)
        #expect(tunnel.starts == 1)
    }
}

/// The language of a new app.
struct FirstLanguageTests {
    private func first(_ country: String?, region: String? = "VN", zone: String = "Asia/Ho_Chi_Minh") async -> Language {
        await Language.first(country: { country }, region: region, zone: zone)
    }

    /// The phone speaks Vietnamese in all of these.
    @Test func followsTheAddress() async {
        #expect(await first("VN") == .vi)
        #expect(await first("VN", region: "US", zone: "America/New_York") == .vi)
        #expect(await first("US") == .en, "abroad, whatever the phone is set to")
    }

    @Test(arguments: [("VN", "Asia/Ho_Chi_Minh", .vi), ("VN", "Asia/Saigon", .vi), ("US", "Asia/Ho_Chi_Minh", .en), ("VN", "Europe/Berlin", .en), (nil, "Asia/Ho_Chi_Minh", .en)] as [(String?, String, Language)])
    func asksThePhoneWithoutAnAnswer(_ region: String?, _ zone: String, _ language: Language) async {
        #expect(await first(nil, region: region, zone: zone) == language)
    }

    @Test func waitsForASecondAtMost() async {
        let clock = ContinuousClock(), start = clock.now
        let language = await Language.first(country: {
            try? await Task.sleep(for: .seconds(20))
            return "US"
        }, region: "VN", zone: "Asia/Ho_Chi_Minh")
        #expect(language == .vi && clock.now - start < .seconds(3))
    }

    @Test func staysWithWhoeverHasOne() {
        #expect(Language.mayBegin(isNew: true, isSettled: false, isChosenHere: false))
        #expect(!Language.mayBegin(isNew: false, isSettled: false, isChosenHere: false), "an update")
        #expect(!Language.mayBegin(isNew: true, isSettled: true, isChosenHere: false), "chosen in the app")
        #expect(!Language.mayBegin(isNew: true, isSettled: false, isChosenHere: true), "chosen in Settings")
    }

    @MainActor @Test func isNewOnlyOnce() {
        let services = Demo.services(for: "ob-welcome")
        #expect(!AppModel(services).isNew)
        services.defaults.removeObject(forKey: "setup")
        services.defaults.removeObject(forKey: "paused")
        let new = AppModel(services)
        #expect(new.isNew)
        new.reach(.local)
        #expect(!AppModel(services).isNew)
    }

    @Test func readsTheCountry() {
        #expect(Language.country(in: "fl=1\nh=mcp.unhand.dev\nip=::1\nloc=VN\ntls=TLSv1.3\n") == "VN")
        for text in ["", "loc=", "loc=XX\n", "<html>loc=VN</html>"] { #expect(Language.country(in: text) == nil) }
    }
}

struct SetupTests {
    private func resumed(_ stored: String?, isPaired: Bool = false, hasOffered: Bool = true, isDeveloperModeOn: Bool? = nil) -> Setup {
        Setup.resumed(from: stored, isPaired: isPaired, hasOffered: hasOffered, isDeveloperModeOn: isDeveloperModeOn)
    }

    /// Also with what older versions stored.
    @Test(arguments: [
        (nil, .done), ("start", .start), ("test", .start), ("connect", .add), ("add", .add), ("try", .try), ("away", .away), ("voice", .done), ("last", .done), ("done", .done), ("something new", .done),
    ] as [(String?, Setup)])
    func resumesPaired(_ stored: String?, _ step: Setup) { #expect(resumed(stored, isPaired: true) == step) }

    @Test(arguments: [
        (nil, true, nil, .welcome), ("welcome", true, true, .welcome),
        // The question about the local network comes first, whatever was stored: the button of Welcome brings it.
        ("local", false, true, .welcome), ("pair", false, nil, .welcome), ("check", false, nil, .welcome), ("done", false, true, .welcome),
        // Then Developer Mode, if it isn't on.
        ("local", true, nil, .developer), ("local", true, true, .pair), ("developer", true, nil, .developer), ("developer", true, true, .pair), ("about", true, nil, .developer),
        // After the restart, unless iOS says that it is still off.
        ("pair", true, nil, .pair), ("pair", true, true, .pair), ("pair", true, false, .developer), ("done", true, nil, .pair),
    ] as [(String?, Bool, Bool?, Setup)])
    func resumesWithoutPairing(_ stored: String?, _ hasOffered: Bool, _ isOn: Bool?, _ step: Setup) {
        #expect(resumed(stored, hasOffered: hasOffered, isDeveloperModeOn: isOn) == step)
    }

    @Test func goesFromThePhoneToTheAI() {
        #expect(Setup.allCases == [.welcome, .local, .developer, .pair, .vpn, .start, .add, .try, .away, .done])
        #expect(Setup.allCases.map(\.number) == [nil, 1, 1, 2, 3, 3, 4, 5, 5, nil])
        #expect(Setup.done.next == .done)
    }

    /// Turning on Developer Mode restarts the phone, and the app has to open on the step after it.
    @MainActor @Test func opensOnPairingAfterTheRestart() {
        var services = Demo.services(for: "ob-dev")
        let before = AppModel(services)
        #expect(before.setup == .developer)
        before.leaveForDeveloperMode()
        #expect(before.setup == .developer) // it is still on the screen
        services.isDeveloperModeOn = { nil }
        #expect(AppModel(services).setup == .pair)
        services.isDeveloperModeOn = { false }
        #expect(AppModel(services).setup == .developer)
    }

    @MainActor @Test func leavesOutWhatIsDone() {
        let new = AppModel(Demo.services(for: "ob-local"))
        #expect(!new.isNeedless(.local) && !new.isNeedless(.developer))
        var services = Demo.services(for: "ob-pair")
        services.isDeveloperModeOn = { true }
        let later = AppModel(services)
        #expect(later.isNeedless(.local) && later.isNeedless(.developer) && later.isNeedless(.vpn) && !later.isNeedless(.start))
    }
}

/// The offer to pair, which outlives the page that starts it.
@MainActor struct OfferTests {
    /// Settings shows the app at once. The pairing comes, or fails, when the test says so.
    private func model(_ name: String = "ob-local") -> (AppModel, finish: (Result<Data, Error>) -> Void) {
        var services = Demo.services(for: name)
        let (answers, tell) = AsyncStream<Result<Data, Error>>.makeStream()
        services.pair = { onOffer in
            onOffer()
            for await answer in answers { return try answer.get() }
            throw CancellationError()
        }
        services.cancelPairing = { tell.yield(.failure(Core.Failure(why: "stopped"))) }
        return (AppModel(services), { tell.yield($0) })
    }

    private func wait(until isRight: () -> Bool) async { for _ in 0..<60 where !isRight() { try? await Task.sleep(for: .milliseconds(20)) } }

    @Test func pairsOnce() async {
        let (model, finish) = model()
        var count = 0
        #expect(await model.offer { count += 1 })
        #expect(model.hasOffered && model.isOffering)
        #expect(await model.offer { count += 10 }) // the next page asks too, and joins the same offer
        finish(.success(Data([1])))
        await wait { model.isPaired && !model.isOffering }
        #expect(count == 1)
        #expect(model.isPaired && model.pairingProblem == nil)
    }

    /// The back arrow is no failure, four minutes without an answer are one.
    @Test func saysWhyItEnded() async {
        let (model, finish) = model()
        _ = await model.offer {}
        model.cancelPairing()
        await wait { !model.isOffering }
        #expect(!model.isOffering && model.pairingProblem == nil && !model.isPaired)
        _ = await model.offer {}
        finish(.failure(Core.Failure(why: "stopped")))
        await wait { !model.isOffering }
        #expect(model.pairingProblem == "stopped")
    }

    @Test func refused() async {
        let model = AppModel(Demo.services(for: "ob-local-refused"))
        #expect(await !model.offer {})
        #expect(model.pairingProblem == "local-network" && !model.hasOffered)
    }
}

struct DeveloperModeTests {
    /// A name that iOS doesn't have is answered like one that it keeps to itself.
    @Test func unknownIsNotOff() { #expect(DeveloperMode.read("security.mac.amfi.no_such_name") == nil) }

    @Test func readsOnAndOff() {
        #expect(DeveloperMode.read("hw.physicalcpu") == true)
        #expect(DeveloperMode.read("kern.singleuser") == false)
    }

    /// Longer or shorter than a number: not the value that we know.
    @Test func otherSizesAreUnknown() { #expect(DeveloperMode.read("kern.osversion") == nil) }
}

struct AssistantTests {
    /// What the versions in the field have stored.
    @Test(arguments: [("ChatGPT", .chatGPT), ("Claude", .claude), ("Gemini", .chatGPT), ("Claude Code", .chatGPT), ("Codex", .chatGPT), (nil, .chatGPT), ("gone", .chatGPT)] as [(String?, Assistant)])
    @MainActor func readsTheStoredOne(_ stored: String?, _ assistant: Assistant) {
        let services = Demo.services(for: "ctl-ready")
        services.defaults.set(stored, forKey: "assistant")
        #expect(AppModel(services).assistant == assistant)
    }

    /// These, and no programs of a computer's terminal.
    @Test func offersThree() {
        #expect(Assistant.allCases == [.chatGPT, .claude, .other])
        for assistant in Assistant.allCases { #expect(assistant.lines.count == (assistant == .chatGPT ? 0 : 3)) }
    }

    /// Links that the apps take, but not where the app can't add a server.
    @Test func opensTheAppWhereItCan() {
        #expect(Assistant.chatGPT.pageToOpen?.absoluteString == "https://chatgpt.com/plugins#no_universal_links")
        #expect(Assistant.claude.pageToOpen?.absoluteString == "https://claude.ai/customize/connectors?modal=add-custom-connector")
        #expect(Assistant.other.pageToOpen == nil)
        #expect(Assistant.allCases.map(\.chat?.absoluteString) == ["https://chatgpt.com/#native", "https://claude.ai/new", nil])
    }

    @Test func saysWhatItOpens() { #expect(Assistant.allCases.map(\.pageName) == ["chatgpt.com", "Claude", Assistant.other.name]) }

    /// Looks for the apps of the AIs once, and begins with the one that is there, unless the owner has chosen.
    @MainActor @Test func beginsWithTheAppThatIsThere() async throws {
        let services = Demo.services(for: "ctl-find-claude"), tunnel = try #require(services.tunnel as? DemoTunnel), model = AppModel(services)
        func run(_ model: AppModel, until isRight: () -> Bool) async {
            let run = Task { await model.run() }
            for _ in 0..<80 where !isRight() { try? await Task.sleep(for: .milliseconds(50)) }
            run.cancel()
        }
        #expect(model.assistant == .chatGPT)
        await run(model) { model.assistant == .claude }
        #expect(model.assistant == .claude)
        let next = AppModel(services)
        await run(next) { tunnel.heard.count > 6 }
        #expect(tunnel.heard.filter { $0 == "apps" }.count == 1, "never again")

        let chosen = Demo.services(for: "ctl-find-claude")
        chosen.defaults.set("other", forKey: "assistant")
        let other = AppModel(chosen)
        await run(other) { chosen.defaults.array(forKey: "apps") != nil }
        #expect(other.assistant == .other && chosen.defaults.array(forKey: "apps") as? [String] == ["com.anthropic.claude"])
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
        try write("900-a", [(AddressCall.formerClient, 899, false), (AddressCall.client, 900, false)])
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

@MainActor struct CallTitleTests {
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
    /// The tunnel counts the hellos of AIs only since a certain version of the core.
    @Test func readsTheStatusOfTheCore() throws {
        let new = try JSONDecoder().decode(Status.self, from: Data(#"{"relay":"ready","phone":"ready","calls":3,"hellos":2,"network":"wifi"}"#.utf8))
        #expect(new.hellos == 2 && new.calls == 3)
        #expect(try JSONDecoder().decode(Status.self, from: Data(#"{"relay":"ready","phone":"ready","calls":3,"network":"wifi"}"#.utf8)).hellos == nil)
    }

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
        #expect(secrets.passcode == nil, "who updates has not agreed to unlocking")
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
