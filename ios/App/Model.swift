import SwiftUI

/// What the screen shows, and what its buttons do.
@MainActor @Observable
final class Model {
    enum Step {
        case unpaired
        /// Pairing: `offered` when Settings shows this app.
        case offering, offered
        case on, paused
    }

    private(set) var step: Step
    /// Whether AIs may call in. When not, what `step` stands for goes on.
    private(set) var isOpen = Shared.isOpen
    private(set) var secrets: Secrets
    /// How the tunnel is doing. Nil: not known yet.
    private(set) var status: Status?
    private(set) var isLoadingImage = false
    /// iOS asks the owner about the VPN now.
    private(set) var isAsking = false
    /// Why the last attempt failed. Nothing is tried again before `retry`.
    private(set) var problem: String?
    /// It can't be said yet whether it works.
    var isStarting: Bool {
        guard problem == nil else { return false }
        guard let status else { return true }
        switch status.phone {
        case "checking", "developer-image-missing": return true
        case "pairing-service-not-found": return status.network == "none"
        case "mobile-data": return status.network != "mobile" // iOS needs a moment to notice another network
        default: return false
        }
    }

    /// One for the screen and for Siri, which starts the app without a screen.
    static let shared = Model()

    @ObservationIgnored private let vpn = Vpn()
    /// When the tunnel was last started anew for Wi-Fi.
    @ObservationIgnored private var renewed = Date.distantPast
    @ObservationIgnored private var pairing: Pairing?
    private static let paused = "paused"

    private init() {
        let secrets = Secrets.load() ?? Secrets()
        self.secrets = secrets
        step = secrets.pairing == nil ? .unpaired : UserDefaults.standard.bool(forKey: Self.paused) ? .paused : .on
    }

    /// As long as the app is open: keeps the tunnel on, and looks every second how it is doing.
    func run() async {
        await vpn.load()
        while !Task.isCancelled {
            if UIApplication.shared.applicationState == .active {
                vpn.isShown = true
                if step == .on, problem == nil { await attempt(look) }
            }
            try? await Task.sleep(for: .seconds(1))
        }
    }

    private func look() async throws {
        if !vpn.isOn {
            (status, isAsking) = (nil, vpn.isNew)
            defer { isAsking = false }
            try await vpn.turnOn()
        }
        status = await vpn.ask(isOpen ? "open" : "closed")
        // iOS ties a tunnel to the network the phone is on, and at times misses that Wi-Fi came after mobile data. Only a new
        // tunnel helps then, and should that not help, it is not done over and over.
        if status?.phone == "mobile-data", status?.network == "wifi", renewed.timeIntervalSinceNow < -20 {
            renewed = .now
            return try await vpn.turnOff() // the next look turns it on again
        }
        guard status?.phone == "developer-image-missing", let pairing = secrets.pairing else { return }
        isLoadingImage = true
        defer { isLoadingImage = false }
        try await DeveloperImage.mount(pairing: pairing)
        status = await vpn.ask("woke")
    }

    /// Looks again. If it did not work, everything starts anew, as when switched off and on.
    func retry() async {
        problem = nil
        guard step == .on else { return }
        status = status?.phone == "ready" ? await vpn.ask("woke") : nil
        if status == nil { await attempt(vpn.turnOff) } // `look` turns it on again
    }

    func pair() async {
        problem = nil
        step = .offering
        let pairing = Pairing()
        self.pairing = pairing
        await attempt { [self] in
            secrets.pairing = try await pairing.run { [weak self] in self?.step = .offered }
            try secrets.save()
            try await vpn.turnOff() // it still has the pairing before this one
        }
        // Whoever stops pairing again goes on with what there was.
        if problem == "stopped", secrets.pairing != nil { problem = nil }
        setPaused(false)
    }

    func cancelPairing() { pairing?.cancel() }

    func setPaused(_ isPaused: Bool) {
        UserDefaults.standard.set(isPaused, forKey: Self.paused)
        step = secrets.pairing == nil ? .unpaired : isPaused ? .paused : .on
        guard isPaused else { return }
        (problem, status) = (nil, nil)
        Task { await attempt(vpn.turnOff) }
    }

    func setOpen(_ isOpen: Bool) {
        self.isOpen = isOpen
        Shared.isOpen = isOpen
        Task { status = await vpn.ask(isOpen ? "open" : "closed") ?? status }
    }

    /// For Siri, before it opens ChatGPT: switches everything on, and tells the tunnel, as iOS may stop this app right after.
    func talk() async throws {
        guard secrets.pairing != nil else { throw Core.Failure(why: "unpaired") }
        setPaused(false)
        setOpen(true)
        problem = nil
        await vpn.load()
        for _ in 0..<15 {
            try await look()
            guard isStarting else { break }
            try await Task.sleep(for: .milliseconds(200))
        }
        _ = await vpn.ask("talk")
    }

    /// Has the button called `name` pressed as an AI would do it, by the address. The answer: why it failed.
    func press(_ name: String) async -> String? {
        var request = URLRequest(url: URL(string: secrets.address)!, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.allHTTPHeaderFields = ["Content-Type": "application/json", "Accept": "application/json, text/event-stream"]
        request.httpBody = try? JSONSerialization.data(withJSONObject: [
            "jsonrpc": "2.0", "id": 1, "method": "tools/call",
            "params": ["name": "phone_touch", "arguments": ["action": "tap", "text": name, "why": "Kiểm tra"]],
        ])
        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            let result = (try JSONSerialization.jsonObject(with: data) as? [String: Any])?["result"] as? [String: Any]
            guard result?["isError"] as? Bool != false else { return nil }
            // Written for an AI, with the screen in the lines after the first.
            let text = (result?["content"] as? [[String: Any]])?.first?["text"] as? String
            return text?.components(separatedBy: "\n").first?.replacing("LỖI: ", with: "").replacing("nhờ người dùng ", with: "") ?? "Máy chủ trung gian trả lời lạ."
        } catch { return error.localizedDescription }
    }

    /// The address before it ends to work.
    func changeAddress() async {
        secrets.changeAddress()
        await attempt { try self.secrets.save() }
        status = await vpn.ask("account")
    }

    private func attempt(_ work: () async throws -> Void) async {
        do { try await work() } catch { problem = (error as? Core.Failure)?.why ?? error.localizedDescription }
    }
}
