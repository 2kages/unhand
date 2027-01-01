import Foundation
import Testing
@testable import Unhand

/// The first start fails at times where a second one works. What passes by itself is tried again, and the owner only sees that it goes on.
@Suite(.serialized) @MainActor struct FirstStartTests {
    /// Starts and answers as the test says.
    final class Tunnel: TunnelControl {
        var isShown = false, isOn = false, isNew = false
        /// What goes wrong at the next starts.
        var faults: [String] = []
        /// What it says about the phone, one after the other. The last one stays.
        var phone = ["ready"]
        var relay = "ready", network = "wifi"
        private(set) var starts = 0, heard: [String] = []

        func load() async {}
        func turnOff() async throws { isOn = false }
        func turnOn() async throws {
            starts += 1
            if !faults.isEmpty { throw Core.Failure(why: faults.removeFirst()) }
            isOn = true
        }
        func ask(_ what: String, with: String?) async -> Status? {
            guard isOn else { return nil }
            heard.append(what)
            return Status(relay: relay, phone: phone.count > 1 ? phone.removeFirst() : phone[0], calls: 0, network: network)
        }
    }

    private func model(_ tunnel: Tunnel, patience: TimeInterval = 4, _ change: (inout Services) -> Void = { _ in }) -> AppModel {
        var services = Demo.services(for: "ctl-ready")
        (services.tunnel, services.patience) = (tunnel, patience)
        change(&services)
        return AppModel(services)
    }

    /// Runs the model as the app does. The answer: every state that the owner saw on the way.
    private func watch(_ model: AppModel, for seconds: Double, until isEnd: () -> Bool) async -> [Mark] {
        let run = Task { await model.run() }
        defer { run.cancel() }
        var seen: [Mark] = []
        for _ in 0..<Int(seconds * 50) {
            if seen.last != model.control.mark { seen.append(model.control.mark) }
            if isEnd() { break }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return seen
    }

    /// The core looks again by itself a second later, so its first failure is no news.
    @Test(arguments: ["pairing-service-not-found", "verify: timed out", "tunnel-off"])
    func waitsForTheCore(_ why: String) async {
        let tunnel = Tunnel()
        tunnel.phone = ["checking", why, why, "ready"]
        let model = model(tunnel)
        #expect(await watch(model, for: 6) { model.control.mark == .live } == [.busy, .live])
        #expect(tunnel.starts == 1)
    }

    @Test func saysSoWhenItDoesNotPass() async {
        let tunnel = Tunnel()
        tunnel.phone = ["pairing-service-not-found"]
        let model = model(tunnel, patience: 1.5)
        #expect(await watch(model, for: 6) { model.control.mark == .fail } == [.busy, .fail])
        #expect(model.control.fix == .retry)
    }

    @Test func startsTheVpnAgain() async {
        let tunnel = Tunnel()
        tunnel.faults = ["vpn"]
        let model = model(tunnel)
        #expect(await watch(model, for: 6) { model.control.mark == .live } == [.busy, .live])
        #expect(tunnel.starts == 2 && model.problem == nil)
    }

    @Test(arguments: ["verify: timed out", "download", "The request timed out."])
    func fetchesTheImageAgain(_ why: String) async {
        let tunnel = Tunnel()
        tunnel.phone = ["developer-image-missing"]
        var mounts = 0
        let model = model(tunnel) {
            $0.mountDeveloperImage = { _ in
                mounts += 1
                if mounts == 1 { throw Core.Failure(why: why) }
                tunnel.phone = ["ready"]
            }
        }
        #expect(await watch(model, for: 6) { model.control.mark == .live } == [.busy, .live])
        #expect(mounts == 2)
    }

    /// Right after it the core still says what it saw before.
    @Test func mountsTheImageOnce() async {
        let tunnel = Tunnel()
        tunnel.phone = ["developer-image-missing"]
        var mounts = 0
        let model = model(tunnel) {
            $0.mountDeveloperImage = { _ in
                mounts += 1
                tunnel.phone = ["developer-image-missing", "developer-image-missing", "ready"]
            }
        }
        #expect(await watch(model, for: 6) { model.control.mark == .live } == [.busy, .live])
        #expect(mounts == 1)
    }

    /// Only the owner can do something about these, so they don't wait.
    @Test(arguments: [("vpn-refused", Mark.fail), ("restart-needed", .wait), ("pairing-rejected", .wait), ("mobile-data", .wait)])
    func saysAtOnceWhatStays(_ why: String, _ mark: Mark) async {
        let tunnel = Tunnel()
        var tries = 0
        switch why {
        case "vpn-refused": tunnel.faults = [why, why]
        case "restart-needed": tunnel.phone = ["developer-image-missing"]
        default: (tunnel.phone, tunnel.network) = ([why], why == "mobile-data" ? "mobile" : "wifi")
        }
        let model = model(tunnel, patience: 30) {
            $0.mountDeveloperImage = { _ in
                tries += 1
                throw Core.Failure(why: why)
            }
        }
        _ = await watch(model, for: 2) { model.control.mark == mark }
        #expect(model.control.mark == mark)
        #expect(tunnel.starts == 1 && tries <= 1)
    }

    /// The phone left its Wi-Fi while the image came. Once it is back, all goes on without a tap.
    @Test func goesOnAfterMobileData() async {
        let tunnel = Tunnel()
        tunnel.phone = ["developer-image-missing"]
        let model = model(tunnel) {
            $0.mountDeveloperImage = { _ in
                (tunnel.phone, tunnel.network) = (["mobile-data"], "mobile")
                Task {
                    try? await Task.sleep(for: .seconds(1.5))
                    (tunnel.phone, tunnel.network) = (["ready"], "wifi")
                }
                throw Core.Failure(why: "mobile-data")
            }
        }
        #expect(await watch(model, for: 6) { model.control.mark == .live } == [.busy, .wait, .live])
    }

    /// Apple's tools are missing in a first setup, and come over the internet. So Airplane Mode leads nowhere there, and only Wi-Fi is asked for.
    @Test(arguments: [(Setup.start, Language.en), (.start, .vi), (.done, .en), (.done, .vi)])
    func asksForWifiOnlyInTheSetup(_ setup: Setup, _ language: Language) async {
        let before = UserDefaults.standard.object(forKey: "AppleLanguages"), old = Language.now
        defer {
            Language.choose(old)
            UserDefaults.standard.set(before, forKey: "AppleLanguages")
        }
        Language.choose(language)
        let tunnel = Tunnel()
        (tunnel.phone, tunnel.network) = (["mobile-data"], "mobile")
        for reconnect in [nil, Reconnect(page: URL(string: "https://example.com")!, isInCall: { false }, hasMobileData: { true })] {
            tunnel.isOn = false
            let model = model(tunnel) {
                $0.reconnect = reconnect
                $0.defaults.set(setup.rawValue, forKey: "setup")
            }
            _ = await watch(model, for: 3) { model.control.mark == .wait }
            let words = [say(model.control.title), model.control.detail].compactMap(\.self).joined(separator: " ")
            #expect(model.control.mark == .wait && model.control.symbol == "wifi" && words.contains("Wi-Fi"))
            if setup == .start {
                #expect(!words.contains("Airplane") && !words.contains("máy bay") && model.control.fix == nil, "\(words)")
            } else if reconnect == nil {
                #expect(words.contains(language == .en ? "Airplane" : "máy bay"), "\(words)")
            } else {
                #expect(model.control.fix == .addShortcut)
            }
        }
    }

    /// From mobile data to Wi-Fi in a first setup: iOS leaves the tunnel at mobile data, Apple's tools are missing, and nobody taps.
    @Test func finishesTheSetupOnceThereIsWifi() async {
        let tunnel = Tunnel()
        (tunnel.phone, tunnel.network) = (["mobile-data"], "mobile")
        var mounts = 0
        let model = model(tunnel) {
            $0.defaults.set("start", forKey: "setup")
            $0.mountDeveloperImage = { _ in
                mounts += 1
                tunnel.phone = ["ready"]
            }
        }
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            tunnel.network = "wifi"
            for _ in 0..<200 where tunnel.starts < 2 { try? await Task.sleep(for: .milliseconds(20)) }
            if tunnel.starts == 2 { tunnel.phone = ["developer-image-missing"] } // the new tunnel is on Wi-Fi
        }
        #expect(await watch(model, for: 10) { model.control.mark == .live } == [.busy, .wait, .busy, .live])
        #expect(mounts == 1 && tunnel.starts == 2 && model.problem == nil)
    }

    /// Whoever switches control off meanwhile doesn't get the VPN back.
    @Test func staysOffWhenSwitchedOff() async {
        let tunnel = Tunnel()
        tunnel.faults = ["vpn"]
        let model = model(tunnel)
        let run = Task { await model.run() }
        defer { run.cancel() }
        for _ in 0..<50 where tunnel.starts == 0 { try? await Task.sleep(for: .milliseconds(20)) }
        model.setPaused(true)
        try? await Task.sleep(for: .seconds(2))
        #expect(tunnel.starts == 1 && !tunnel.isOn && model.problem == nil && model.control.mark == .off)
    }

    // MARK: the test

    private func test(_ tunnel: Tunnel, press: @escaping (Int, SelfTest?) -> String?, presses: inout Int) async -> SelfTest {
        var test: SelfTest?, count = 0
        let model = model(tunnel, patience: 12) {
            $0.press = { _, _ in
                count += 1
                return press(count, test)
            }
        }
        let run = Task { await model.run() }
        defer { run.cancel() }
        for _ in 0..<100 where model.control.mark != .live { try? await Task.sleep(for: .milliseconds(20)) }
        let new = SelfTest(model)
        test = new
        await new.run()
        presses = count
        return new
    }

    @Test func pressesAgain() async {
        var presses = 0
        let test = await test(Tunnel(), press: { count, test in
            if count == 1 { return "screen reader: timed out" }
            if count == 3 { test?.pressed() } // the second one missed
            return nil
        }, presses: &presses)
        #expect(test.hasPassed && test.fault == nil && presses == 3)
    }

    /// The relay may be further behind than five seconds: one try to reach it takes up to fifteen.
    @Test func waitsForTheRelay() async {
        let tunnel = Tunnel()
        tunnel.relay = "connecting"
        Task {
            try? await Task.sleep(for: .seconds(7.5))
            tunnel.relay = "ready"
        }
        var presses = 0
        let test = await test(tunnel, press: { _, test in
            test?.pressed()
            return tunnel.relay == "ready" ? nil : "offline"
        }, presses: &presses)
        #expect(test.hasPassed && presses == 1)
    }

    // MARK: what it was

    /// Why each try failed stays on this phone, for whoever looks into it.
    @Test func remembersWhyItFailed() async {
        let tunnel = Tunnel()
        tunnel.faults = ["vpn"]
        tunnel.phone = ["checking", "verify: timed out", "verify: timed out", "ready"]
        let model = model(tunnel)
        _ = await watch(model, for: 8) { model.control.mark == .live }
        #expect(model.tries.map { $0.split(separator: " ", maxSplits: 1).last.map(String.init) } == ["vpn: vpn", "phone: verify: timed out", "phone: ready"])
        #expect(AppModel(model.services).tries == model.tries, "the next start")
    }

    /// Whoever gets the list must not get into the phone with it, or read what was on the screen.
    @Test func keepsSecretsOut() async {
        let model = model(Tunnel()) { services in
            let address = services.secrets.address
            services.press = { _, _ in "No answer from \(address)\nApp: Notes, my diary" }
        }
        _ = await model.press("x")
        #expect(model.tries.count == 1 && model.tries[0].hasSuffix("press: No answer from https://\(Shared.relayHost)/mcp/……"))
        let second = self.model(Tunnel()) { $0.press = { _, _ in "\"Go\" is in 2 places, nothing was touched. Call again with el: [3] \"Go, said my doctor\"" } }
        _ = await second.press("x")
        #expect(second.tries.last?.hasSuffix("press: \"Go\" is in 2 places") == true)
    }
}
