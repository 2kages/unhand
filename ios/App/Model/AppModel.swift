import SwiftUI

/// What the screens show, and what their buttons do.
@MainActor @Observable
final class AppModel {
    enum Step {
        case unpaired
        /// Pairing: `offered` when Settings shows this app.
        case offering, offered
        case on, paused
    }

    /// Nobody has used this app here yet.
    let isNew: Bool
    private(set) var step: Step
    /// Whether AIs may call in. When not, what `step` stands for goes on.
    private(set) var isOpen: Bool
    private(set) var secrets: Secrets
    /// How the tunnel is doing. Nil: not known yet.
    private(set) var status: Status? { didSet { watchPhone() } }
    private(set) var isLoadingImage = false
    /// Apple's developer image was put on the phone since the app started.
    private(set) var isImageLoaded = false
    /// iOS asks the owner about the VPN now.
    private(set) var isAsking = false
    /// Why the last attempt failed. Nothing is tried again before `retry`.
    private(set) var problem: String?
    /// Why the last pairing failed.
    private(set) var pairingProblem: String?

    /// How far the owner has come with setting up.
    private(set) var setup: Setup
    /// The owner put off the rest of it.
    private(set) var isSetupLater: Bool
    /// The AI that the owner picked last.
    private(set) var assistant: Assistant
    /// This app has been in Settings once, so iOS has asked about the local network.
    private(set) var hasOffered: Bool

    /// The connection to the relay takes a moment each time. This one takes longer, and the owner may give it a push.
    private(set) var isStuck = false
    /// How long screenshots stay.
    private(set) var keep: Keep
    /// When the address was changed. See `User.all`.
    private(set) var cut: Date?
    /// The phone was on mobile data and waits for the owner to turn on Airplane Mode until control is open.
    private(set) var needsAirplaneMode = false
    /// The shortcut that turns Airplane Mode on and off.
    private(set) var shortcut: Reconnect.Known
    /// Why each try to start failed, and when. It stays on this phone.
    private(set) var tries: [String]
    /// It would end a call, so the owner is asked first.
    var asksAboutCall = false

    /// One for the screen and for Siri, which starts the app without a screen.
    static let shared = AppModel(Demo.services ?? .live)

    @ObservationIgnored let services: Services
    @ObservationIgnored private var looking: Task<Void, Error>?
    /// Since when the phone lets nobody in, for a reason that may pass by itself.
    @ObservationIgnored private var failing: Date?
    /// It didn't pass.
    private var hasFailed = false
    /// When Apple's developer image was last put on the phone.
    @ObservationIgnored private var mounted = Date.distantPast
    /// When the tunnel was last started anew for Wi-Fi.
    @ObservationIgnored private var renewed = Date.distantPast
    @ObservationIgnored private var isPairingCancelled = false
    /// When old screenshots were last looked for.
    @ObservationIgnored private var cleaned = Date.distantPast
    /// When the shortcut was last started.
    @ObservationIgnored private var reconnected: Date?
    /// Since when the relay doesn't answer.
    @ObservationIgnored private var lost: Date?
    @ObservationIgnored private var hasAskedForApps = false
    /// The last reason of each part in `tries`.
    @ObservationIgnored private var noted: [String: String] = [:]
    private var tunnel: TunnelControl { services.tunnel }

    private enum Key { static let paused = "paused", setup = "setup", isSetupLater = "setupLater", assistant = "assistant", hasOffered = "offered", shortcut = "shortcut", cut = "cut", unlocks = "unlocks", apps = "apps", tries = "tries" }

    init(_ services: Services) {
        self.services = services
        // The Keychain outlives a deleted app, but its VPN and what it remembered don't. So a new one starts at the beginning. The address
        // stays, for the AIs that have it. Every version stores `paused` when it pairs, so an update isn't taken for a new app.
        var secrets = services.secrets
        isNew = [Key.setup, Key.paused].allSatisfy { services.defaults.object(forKey: $0) == nil }
        let hasForgotten = isNew && secrets.pairing != nil
        if hasForgotten { secrets.pairing = nil }
        // Nobody has agreed to this yet in a new app.
        let isUnasked = secrets.passcode != nil && !services.defaults.bool(forKey: Key.unlocks)
        if isUnasked { secrets.passcode = nil }
        self.secrets = secrets
        isOpen = services.isOpen
        let isPaired = secrets.pairing != nil, stored = services.defaults.string(forKey: Key.setup)
        step = !isPaired ? .unpaired : services.defaults.bool(forKey: Key.paused) ? .paused : .on
        let hasOffered = services.defaults.bool(forKey: Key.hasOffered)
        self.hasOffered = hasOffered
        setup = Setup.resumed(from: stored, isPaired: isPaired, hasOffered: hasOffered, isDeveloperModeOn: services.isDeveloperModeOn())
        isSetupLater = services.defaults.bool(forKey: Key.isSetupLater)
        assistant = services.defaults.string(forKey: Key.assistant).flatMap(Assistant.init) ?? .chatGPT
        keep = services.keep
        shortcut = services.defaults.string(forKey: Key.shortcut).flatMap(Reconnect.Known.init) ?? .missing
        cut = services.defaults.object(forKey: Key.cut) as? Date
        tries = services.defaults.stringArray(forKey: Key.tries) ?? []
        if hasForgotten || isUnasked { try? services.save(secrets) }
    }

    var isPaired: Bool { secrets.pairing != nil }

    /// The pages of the setup are on the screen.
    var isSettingUp: Bool { setup != .done && !isSetupLater }

    /// It can't be said yet whether it works.
    var isStarting: Bool {
        guard problem == nil else { return false }
        guard let status else { return true }
        switch status.phone {
        case "checking", "developer-image-missing": return true
        case "pairing-service-not-found" where status.network == "none": return true
        case "mobile-data": return status.network != "mobile" // iOS needs a moment to notice another network
        case let why: return Self.mayPass(why) && !hasFailed // the core goes on trying
        }
    }

    /// Whether another try may help, without the owner.
    private static func mayPass(_ why: String) -> Bool {
        !["ready", "vpn-refused", "pairing-rejected", "mobile-data", "restart-needed"].contains(why) && !why.hasPrefix("Apple: ")
    }

    // MARK: the tunnel

    /// As long as the app is open: keeps the tunnel on, and looks every second how it is doing.
    func run() async {
        await tunnel.load()
        if shortcut == .works { know(.works) } // the words may be in another language by now
        // iOS will ask about the VPN again, so the step that explains it comes first.
        if setup == .start, tunnel.isNew { setup = .vpn }
        while !Task.isCancelled {
            if UIApplication.shared.applicationState == .active {
                tunnel.isShown = true
                // While setting up, the VPN waits until the owner has read what it is for.
                if step == .on, problem == nil, setup > .vpn { await attempt(look) }
                watchRelay()
                reconnectByItself()
                if cleaned.timeIntervalSinceNow < -600 { await clean() }
            }
            try? await Task.sleep(for: .seconds(1))
        }
    }

    private func watchRelay() {
        lost = mcp.mark == .busy && status?.network != "none" ? lost ?? .now : nil
        let isStuck = lost.map { $0.timeIntervalSinceNow < -services.push } ?? false
        if isStuck != self.isStuck { self.isStuck = isStuck }
    }

    private func watchPhone() {
        let phone = status?.phone ?? "checking"
        if phone != "checking" { note("phone", phone) }
        guard !["checking", "developer-image-missing"].contains(phone), Self.mayPass(phone), status?.network != "none" else {
            failing = nil
            if hasFailed { hasFailed = false }
            return
        }
        failing = failing ?? .now
        if !hasFailed, failing!.timeIntervalSinceNow <= -services.patience { hasFailed = true }
    }

    /// Keeps why something failed, each reason once in a row. Never the address, and nothing of the screen, which an answer has in the lines
    /// after the first.
    private func note(_ part: String, _ why: String) {
        var why = String(why.prefix { !$0.isNewline }.prefix(160))
        for secret in [secrets.key, secrets.id, secrets.secret] { why = why.replacing(secret, with: "…") }
        guard noted[part] != why else { return }
        noted[part] = why
        tries = (tries + ["\(Date.now.formatted(.iso8601)) \(part): \(why)"]).suffix(40)
        services.defaults.set(tries, forKey: Key.tries)
    }

    /// What may pass by itself is tried again for a while, before the owner hears of it.
    private func patiently(_ part: String, _ work: () async throws -> Void) async throws {
        let start = Date.now
        var pause = 1.0
        while true {
            do { return try await work() } catch {
                let why = reason(error)
                noted[part] = nil // every try counts here
                note(part, why)
                guard Self.mayPass(why), pause - start.timeIntervalSinceNow < services.patience else { throw error }
                try await Task.sleep(for: .seconds(pause))
                guard step == .on else { throw CancellationError() } // the owner switched it off
                pause *= 2
            }
        }
    }

    /// One look at a time: Home, Siri and `run` may all want one.
    private func look() async throws {
        if let looking { return try await looking.value }
        let task = Task { try await lookNow() }
        looking = task
        defer { looking = nil }
        try await task.value
    }

    private func lookNow() async throws {
        if !tunnel.isOn {
            status = nil
            defer { isAsking = false }
            var isFirst = true
            try await patiently("vpn") {
                if !isFirst { try await tunnel.turnOff() } // what is left of the start before
                (isFirst, isAsking) = (false, tunnel.isNew)
                try await tunnel.turnOn()
            }
        }
        status = await tunnel.ask(isOpen ? "open" : "closed")
        await findApps()
        if status?.phone == "mobile-data" { needsAirplaneMode = true } else if status?.network != "none" { needsAirplaneMode = false }
        // iOS ties a tunnel to the network the phone is on, and at times misses that Wi-Fi came after mobile data. Only a new
        // tunnel helps then, and should that not help, it is not done over and over.
        if status?.phone == "mobile-data", status?.network == "wifi", renewed.timeIntervalSinceNow < -20 {
            renewed = .now
            return try await tunnel.turnOff() // the next look turns it on again
        }
        // Right after the image came, the core may still say what it saw before.
        guard status?.phone == "developer-image-missing", mounted.timeIntervalSinceNow < -20, let pairing = secrets.pairing else { return }
        isLoadingImage = true
        defer { isLoadingImage = false }
        do {
            try await patiently("image") { try await services.mountDeveloperImage(pairing) }
            (isImageLoaded, mounted) = (true, .now)
        } catch let failure as Core.Failure where failure.why == "mobile-data" {} // the core sees it too, and when it is over
        status = await tunnel.ask("woke")
    }

    /// Looks which AIs have their app on this phone, once and never again, and begins with the first of them.
    private func findApps() async {
        guard services.defaults.array(forKey: Key.apps) == nil, status?.phone == "ready" else { return }
        if let found = status?.apps {
            services.defaults.set(found, forKey: Key.apps)
            let first = Assistant.allCases.first { $0.app.map(found.contains) == true }
            if let first, services.defaults.string(forKey: Key.assistant) == nil { assistant = first }
        } else if !hasAskedForApps {
            hasAskedForApps = true
            _ = await tunnel.ask("apps", with: Assistant.allCases.compactMap(\.app).joined(separator: ","))
        }
    }

    /// Looks again. If it did not work, everything starts anew, as when switched off and on.
    func retry() async {
        problem = nil
        guard step == .on else { return }
        status = status?.phone == "ready" ? await tunnel.ask("woke") : nil
        if status == nil { await attempt(tunnel.turnOff) } // `look` turns it on again
    }

    // MARK: Airplane Mode

    /// Opens the page where the owner adds the shortcut.
    func addShortcut() {
        guard let reconnect = services.reconnect else { return }
        know(.offered)
        reconnected = nil
        reconnect.open(reconnect.page)
    }

    /// Has the shortcut run. `isAgreed`: the owner knows that it ends their call.
    func reconnect(isAgreed: Bool = false) {
        guard let reconnect = services.reconnect else { return }
        if !isAgreed, reconnect.isInCall() {
            asksAboutCall = true
            return
        }
        reconnected = .now
        reconnect.open(Reconnect.run)
    }

    /// Shortcuts opened this app again.
    func opened(_ url: URL) {
        switch Reconnect.end(url) {
        case .done: know(.works)
        case .failed: know(.missing)
        case .stopped, nil: break
        }
    }

    /// Once the shortcut has run, the owner need not ask for it any more. Not over and over, and not during a call.
    private func reconnectByItself() {
        let since = reconnected.map { -$0.timeIntervalSinceNow } ?? .infinity
        // Shortcuts never came back to say how it went, so it may not be there. Then its page is offered again.
        if shortcut == .offered, reconnected != nil, since > services.reconnectTime { know(.missing) }
        guard shortcut == .works, step == .on, status?.phone == "mobile-data", status?.network == "mobile",
              since > 120, services.reconnect?.isInCall() == false else { return }
        reconnect()
    }

    private func know(_ shortcut: Reconnect.Known) {
        self.shortcut = shortcut
        services.defaults.set(shortcut.rawValue, forKey: Key.shortcut)
        services.setNotice(shortcut == .works && services.reconnect != nil ? [say(.reconnectNotice), say(.reconnectNoticeBody)] : nil)
    }

    // MARK: pairing

    /// Settings shows this app, or will in a moment.
    var isOffering: Bool { step == .offering || step == .offered }

    /// Offers this app to Settings, where the owner pairs it, unless that goes on already. `done`: it is paired. The answer: whether
    /// Settings shows it now, else `pairingProblem` says why not.
    func offer(done: @escaping () -> Void) async -> Bool {
        if !isOffering {
            step = .offering
            Task { if await pair() { done() } }
        }
        while step == .offering {
            guard (try? await Task.sleep(for: .milliseconds(50))) != nil else { return false }
        }
        return step == .offered
    }

    private func pair() async -> Bool {
        (problem, pairingProblem, isPairingCancelled) = (nil, nil, false)
        // Whoever stops pairing again goes on with what there was.
        defer { setPaused(false) }
        do {
            secrets.pairing = try await services.pair { [weak self] in self?.offered() }
            try services.save(secrets)
            try await tunnel.turnOff() // it still has the pairing before this one
            status = nil
            return true
        } catch {
            if !isPairingCancelled { pairingProblem = reason(error) }
            return false
        }
    }

    private func offered() {
        step = .offered
        hasOffered = true
        services.defaults.set(true, forKey: Key.hasOffered)
    }

    func cancelPairing() {
        guard isOffering else { return }
        isPairingCancelled = true
        services.cancelPairing()
    }

    // MARK: the two switches

    func setPaused(_ isPaused: Bool) {
        services.defaults.set(isPaused, forKey: Key.paused)
        step = secrets.pairing == nil ? .unpaired : isPaused ? .paused : .on
        guard isPaused else { return }
        (problem, status) = (nil, nil)
        Task { await attempt(tunnel.turnOff) }
    }

    func setOpen(_ isOpen: Bool) {
        self.isOpen = isOpen
        services.setOpen(isOpen)
        Task { status = await tunnel.ask(isOpen ? "open" : "closed") ?? status }
    }

    /// Off and on, for a connection to the relay that is stuck.
    func connectAgain() async {
        (lost, isStuck) = (nil, false)
        _ = await tunnel.ask("closed")
        status = await tunnel.ask("open") ?? status
    }

    // MARK: the AI

    /// For Siri and Home, before they open ChatGPT: switches everything on, and tells the tunnel, as iOS may stop this app right
    /// after.
    func talk() async throws {
        guard secrets.pairing != nil else { throw Core.Failure(why: "unpaired") }
        setPaused(false)
        setOpen(true)
        problem = nil
        await tunnel.load()
        for _ in 0..<15 {
            try await look()
            guard isStarting else { break }
            try await Task.sleep(for: .milliseconds(200))
        }
        _ = await tunnel.ask("talk")
    }

    /// From the button in the app, which has a place to say why not. The answer: whether ChatGPT can be opened.
    func talkFromApp() async -> Bool {
        await attempt(talk)
        return problem == nil
    }

    /// Has the button called `name` pressed as an AI would do it, by the address. The answer: why it failed.
    func press(_ name: String) async -> String? {
        let why = await services.press(name, secrets.address)
        if let why { note("press", why.components(separatedBy: ", nothing was")[0]) } // what follows may name what is on the screen
        return why
    }

    /// The address before it ends to work.
    func changeAddress() async {
        secrets.changeAddress()
        await attempt { try services.save(secrets) }
        cut = .now
        services.defaults.set(cut, forKey: Key.cut)
        status = await tunnel.ask("account")
    }

    /// What AIs may open the locked phone with; nil: they may not. Said anew, it may be tried again after it failed.
    func setPasscode(_ passcode: String?) async {
        secrets.passcode = passcode
        services.defaults.set(passcode != nil, forKey: Key.unlocks)
        await attempt { try services.save(secrets) }
        // The core does it as well, but runs only while the AI can use the phone.
        try? FileManager.default.removeItem(at: Shared.history.deletingLastPathComponent().appending(path: "unlocking"))
        status = await tunnel.ask("passcode") ?? status
    }

    /// Whether AIs may open the locked phone, and whether they still can.
    var unlocking: Unlocking {
        secrets.passcode == nil ? .off : status?.unlock == "stopped" ? .stopped : .on
    }

    enum Unlocking { case off, on, stopped }

    /// For a few seconds no AI sees the screen or does anything, as the owner types the passcode. The answer: whether that is sure.
    func holdBack() async -> Bool {
        guard tunnel.isOn else { return true }
        return await tunnel.ask("private") != nil
    }

    // MARK: history

    func keep(_ keep: Keep) async {
        self.keep = keep
        services.setKeep(keep)
        await clean()
    }

    /// While the app is not in front, its tunnel does this.
    private func clean() async {
        cleaned = .now
        await services.history.deletePictures(olderThan: keep)
    }

    // MARK: setting up

    /// Whether a step has nothing to do on this phone.
    func isNeedless(_ step: Setup) -> Bool {
        switch step {
        case .local: isPaired || hasOffered
        case .developer: services.isDeveloperModeOn() == true
        case .vpn: !tunnel.isNew
        case .away: shortcut == .works || services.reconnect?.hasMobileData() != true
        default: false
        }
    }

    func reach(_ step: Setup) {
        store(step)
        setLater(false)
    }

    private func store(_ step: Setup) {
        setup = step
        services.defaults.set(step.rawValue, forKey: Key.setup)
    }

    /// An AI has used this phone, so nothing is left to set up.
    func finishIfUsed() {
        if isSetupLater, setup >= .add { reach(.done) }
    }

    /// The owner goes to turn on Developer Mode. That restarts the phone, so what is stored is the step after it.
    func leaveForDeveloperMode() {
        guard setup == .developer else { return }
        services.defaults.set(Setup.pair.rawValue, forKey: Key.setup)
    }

    func choose(_ assistant: Assistant) {
        self.assistant = assistant
        services.defaults.set(assistant.rawValue, forKey: Key.assistant)
    }

    /// Home, with a card that leads back.
    func setUpLater() { setLater(true) }

    func resumeSetup() { setLater(false) }

    /// "Add the VPN": from here on `run` turns it on, and iOS asks the owner.
    func addVpn() {
        problem = nil
        isAsking = tunnel.isNew
        reach(.start)
    }

    /// Whether iOS is still to ask about the VPN.
    var isVpnNew: Bool { tunnel.isNew }

    private func setLater(_ isLater: Bool) {
        isSetupLater = isLater
        services.defaults.set(isLater, forKey: Key.isSetupLater)
    }

    // MARK: -

    private func attempt(_ work: () async throws -> Void) async {
        do { try await work() } catch is CancellationError {} catch { problem = reason(error) }
    }

    private func reason(_ error: Error) -> String { (error as? Core.Failure)?.why ?? error.localizedDescription }
}
