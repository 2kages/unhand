// The phone as the tools see it: one connection, opened when needed and opened again when it broke.
//
// Opening the screen reader only when a command needs it (`ax`) follows iphone-control (MIT).
import Foundation
import PhoneAX
import PhoneBytes
import PhoneImage
import PhoneServices
import PhoneXPC

/// For one task at a time.
class Phone: Operated, ImagePhone, @unchecked Sendable {
    private(set) var route: Route
    var search = 20.0
    private var link: Link?
    private var ax: Session?
    /// Whether a screen reader was left alone without a word: at first by a process before this one, maybe.
    private var isAstray = true
    private var touch: UniversalHidServiceClient?
    private var keys: IndigoHidClient?
    private var springboard = 0
    /// Whether a process draws web pages.
    private var web: [Int: Bool] = [:]
    var apps: [App] = []
    /// The longer side of the display in its own pixels, 0 when not known.
    private var pixels = 0.0
    /// The last read.
    var last: Screen?
    var did = ""

    init(_ route: Route) { self.route = route }

    /// Lets go of the connection; the next use opens a new one.
    private func dropLink() {
        rest()
        leaveReader()
        link?.handle.close()
        (link, springboard, web) = (nil, 0, [:])
    }

    /// Lets go of finger and keyboard, not of the connection.
    func rest() { (touch, keys) = (nil, nil) }

    func forget() { last = nil }

    func call(_ tool: String, _ args: JSON) async -> Reply { await Tools.call(self, tool, args) }

    private func leaveReader() {
        if ax != nil { (ax, isAstray) = (nil, true) }
    }

    /// Lets go of the screen reader. After its first use it reads the whole screen again whenever something changes there, even
    /// with nobody connected any more, and that makes the phone hot. So it is told to stop, or else ended.
    func unread() async {
        if let ax, !ax.isClosed {
            await ax.close()
            self.ax = nil
        } else { leaveReader() }
        if isAstray, link != nil { isAstray = (try? await endReader()) == nil }
    }

    /// Whether the connection still works. On mobile data iOS opens no new one, so one that works is worth keeping.
    private func isAlive() async -> Bool {
        guard let link else { return false }
        guard let stream = try? await within("connection", 3, { try await link.handle.connect(port: link.entry) }) else { return false }
        stream.close()
        return true
    }

    private func opened() async throws -> Link {
        if let link { return link }
        let new = try await Link.connect(route, search: search)
        (link, route.port) = (new, new.port)
        return new
    }

    /// Opens the way to the phone and looks whether everything needed is there.
    func check() async throws {
        if await !isAlive() { dropLink() }
        for isAgain in [false, true] {
            // A connection opened before the developer image was mounted doesn't show what it brought.
            if isAgain { dropLink() }
            let link = try await opened()
            if [Session.service, UniversalHidServiceClient.rsdServiceName, AppServiceClient.rsdServiceName].allSatisfy(link.has) { return }
        }
        throw Failure(Reason.noImage)
    }

    /// A connection to a service of the phone, by its name.
    func open(_ service: String) async throws -> ByteStream {
        let link = try await opened()
        guard link.has(service) else { throw Failure(Reason.noImage) }
        return try await link.services.open(service)
    }

    func service<Client: RsdService>(_: Client.Type = Client.self) async throws -> Client {
        try await step("service", 5) { [self] in try await connect(Client.self) }
    }

    /// The screen reader.
    func reader() async throws -> Session {
        if let ax, !ax.isClosed { return ax }
        leaveReader()
        let stream = try await step("screen reader", 4) { [self] in try await open(Session.service) }
        let new = try await Session.connect(stream, .seconds(4))
        ax = new
        return new
    }

    /// Process ids and the files they run.
    func processes() async throws -> [(pid: Int, file: String)] {
        let apps = try await service(AppServiceClient.self)
        return try await step("processes", 4) { try await apps.listProcesses() }.compactMap { process in process.executableUrl.map { (Int(process.pid), $0) } }
    }

    private func know(_ pids: Set<Int>) async {
        if springboard != 0, pids.allSatisfy({ web[$0] != nil }) { return }
        guard let all = try? await processes() else { return }
        for (pid, file) in all {
            if file.hasSuffix("/SpringBoard.app/SpringBoard") {
                springboard = pid
            } else if pids.contains(pid) {
                web[pid] = file.contains("com.apple.WebKit.WebContent")
            }
        }
        for pid in pids where web[pid] == nil { web[pid] = false }
    }

    /// The raw elements: the front app's, and what the system shows over it.
    func elements() async throws -> (app: [Element], over: [Element], isComplete: Bool) {
        await know([])
        let ax = try await reader()
        let front = try await ax.frontmostAppWithin(.seconds(3))
        let (app, cutoff) = try await ax.walkReport(front, limit: 400, budget: .seconds(5))
        if app.isEmpty { throw Failure("nothing read of process \(front.pid) (SpringBoard is \(springboard))") }
        var over: [Element] = []
        if springboard != 0, front.pid != springboard { over = try await board(ax) }
        return (app, over, cutoff == nil)
    }

    private func board(_ ax: Session) async throws -> [Element] {
        try await ax.walkReport(ax.appObjectWithin(springboard, .seconds(2)), limit: 80, budget: .seconds(2), prune: TraitBit.statusBar).elements
    }

    /// The screen now. The phone's screen reader can hang: then it is opened again, and at last started again.
    func read() async throws -> Screen {
        var tries = 0
        while true {
            do {
                let screen = try await look()
                last = screen
                return screen
            } catch {
                if tries == 2 || Reason.all.contains("\(error)") { throw error }
            }
            try Task.checkCancellation()
            tries += 1
            leaveReader()
            if tries == 2 {
                if (try? await endReader()) != nil {
                    try await Task.sleep(for: .seconds(1))
                } else if await !isAlive() { dropLink() }
            }
        }
    }

    func end(_ pid: Int) async throws {
        let apps = try await service(AppServiceClient.self)
        try await step("signal", 3) { try await apps.sendSignal(pid: UInt32(pid), signal: 9) }
    }

    /// iOS starts it again when it is asked for.
    private func endReader() async throws {
        if let reader = try await processes().first(where: { $0.file.hasSuffix("/axauditd") }) { try await end(reader.pid) }
    }

    /// What the system itself shows, without asking the app below: it may be waiting for the answer to a question.
    func system() async throws -> [Item] {
        await know([])
        let all = try await board(reader())
        return Screen(app: Array(all.prefix(1)), over: all, web: [], dots: 1, isComplete: true).items
    }

    private func look() async throws -> Screen {
        let (app, over, isComplete) = try await elements()
        let foreign = Set(app.map(\.pid)).subtracting([app[0].pid])
        if !foreign.isEmpty { await know(foreign) }
        if pixels == 0 { pixels = (try? await display()) ?? 0 }
        let long = app[0].frame.map { max($0.w, $0.h) } ?? 0
        return Screen(app: app, over: over, web: foreign.filter { web[$0] == true }, dots: pixels > 0 && long > 0 ? pixels / long : 3, isComplete: isComplete)
    }

    private func display() async throws -> Double {
        let stream = try await step("display", 3) { [self] in try await open("com.apple.coredevice.deviceinfo") }
        let service = try await step("display", 3) { try await CoreDeviceServiceClient(stream: stream) }
        let told = try await step("display", 3) { try await service.invoke("com.apple.coredevice.feature.getdisplayinfo") }
        guard let displays = told["displays"]?.asArray else { throw Failure("no displays") }
        let own = displays.first { $0.asDictionary != nil && $0["external"]?.asBoolean != true }
        let sides = (own?["nativeSize"]?.asArray ?? []).compactMap { $0.asReal ?? $0.asUnsignedInteger.map(Double.init) }
        guard let long = sides.max() else { throw Failure("no size") }
        return long
    }

    /// The screen as a JPEG, with its width and height.
    func picture() async throws -> (jpeg: Data, width: Int, height: Int) {
        let camera = try await service(ScreenCaptureServiceClient.self)
        return try Picture.shrunk(await step("screenshot", 20) { try await camera.takeScreenshot() })
    }

    /// One element as it is now. nil: it is gone.
    func element(_ object: ObjectRef) async throws -> Element? {
        try await reader().elementAttrsWithin(object, [Attr.frame, Attr.label, Attr.placeholder, Attr.activationPoint, Attr.traits, Attr.automationType], .seconds(2))
    }

    /// How an app lies that is wider than high.
    func orientation() async throws -> InterfaceOrientation {
        let board = try await service(SpringBoardServicesClient.self)
        return try await step("orientation", 3) { try await board.getInterfaceOrientation() }
    }

    /// Fingers on the screen: where they are, from 0 to 65535 of the phone held upright, and for how many milliseconds before the
    /// next step. In the end all are up.
    func send(_ path: [(fingers: [(x: UInt16, y: UInt16)], hold: Int)]) async throws {
        if touch == nil {
            touch = try await service()
            // The first touch would come too short, and a switch doesn't take that.
            try await pause(200)
        }
        guard let touch else { return }
        var down: [(x: UInt16, y: UInt16)] = [], failed: Error?
        for (now, hold) in path + [([], 0)] {
            // Whatever happens, every finger is lifted again.
            if failed != nil, !now.isEmpty { continue }
            // Those that are down, and once more each one that is lifted now.
            let all = (0..<max(now.count, down.count)).map { n in
                let at = n < now.count ? now[n] : down[n]
                return TouchscreenContact(identity: UInt8(2 + n), touching: n < now.count, x: at.x, y: at.y)
            }
            if !all.isEmpty { do { try await touch.sendMultitouch(all) } catch { failed = failed ?? error } }
            down = now
            try await pause(hold)
        }
        if let failed {
            self.touch = nil
            throw Failure("touch: \(failed)")
        }
    }

    /// Presses keys together. `page` 0: the keyboard. `hold`: milliseconds after each step.
    func press(_ page: UInt64, _ codes: [UInt64], hold: Int) async throws {
        if keys == nil {
            keys = try await service()
            // It doesn't say when it is ready, and loses what comes before.
            try await pause(200)
        }
        guard let keys else { return }
        var failed: Error?
        // Whatever happens, every key that went down is let go again.
        for (code, state) in codes.map({ ($0, ButtonState.down) }) + codes.reversed().map({ ($0, ButtonState.up) }) {
            do {
                if page == 0 { try await keys.sendKeyboard(usageCode: code, state) } else { try await keys.sendButton(usagePage: page, usageCode: code, state) }
            } catch { failed = failed ?? error }
            try await pause(hold)
        }
        if let failed {
            self.keys = nil
            throw Failure("keys: \(failed)")
        }
    }

    /// The text that was copied last. A large item, such as a photo, would use up the memory iOS gives the extension.
    func copied() async throws -> String? {
        let board = try await service(PasteboardServiceClient.self)
        return try await step("clipboard", 4) { try await board.getText(threshold: 200_000) }
    }

    func copy(_ text: String) async throws {
        let board = try await service(PasteboardServiceClient.self)
        try await step("clipboard", 4) { try await board.setText(text) }
    }
}

/// Exactly so many milliseconds: a finger that moves is on time.
func pause(_ milliseconds: Int) async throws { try await Task.sleep(for: .milliseconds(milliseconds), tolerance: .zero) }
