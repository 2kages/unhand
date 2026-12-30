// The line to the relay (`relay/`), where AIs call. The phone holds it open, so it needs no address of its own.
import Foundation
import PhoneBytes
import Synchronization

private typealias Moment = Bell.Moment

private let ping = Duration.seconds(25)
private let pong = Duration.seconds(10)
/// So long after the last command finger and keyboard are let go.
private let rest = Duration.seconds(60)
/// Tells the relay that the owner switched this off, and that it need not wait for the phone to come back.
private let off: UInt16 = 4001

/// Who this phone is to the relay: random values made by the app.
struct Account: Equatable, Sendable {
    /// Such as `wss://relay.example.com`.
    let relay: String
    let id: String
    /// Proves that this is the phone with that id.
    let secret: String
    /// The part of the MCP address that only the owner and their AI know.
    let key: String
    /// Which build of the app calls in, such as `1.0+45`.
    let version: String
}

/// What the phone is connected to.
enum Network: String, Sendable {
    case none, wifi, mobile
}

/// The phone, as this line needs it.
protocol Operated: AnyObject, Sendable {
    /// How long to look for a way in, in seconds.
    var search: Double { get set }
    /// The last command, in words for the owner.
    var did: String { get set }
    /// Opens the way to the phone and looks whether everything needed is there.
    func check() async throws
    /// Lets go of finger and keyboard.
    func rest()
    /// Lets go of the screen reader.
    func unread() async
    /// Another conversation than before: it has not seen any screen yet.
    func forget()
    func call(_ tool: String, _ args: JSON) async -> Reply
}

/// A command. `from`: who calls.
private struct Job {
    let id: String, tool: String, args: JSON, from: JSON
    let end: Moment
}

final class Line: Sendable {
    /// Commands taken lately, with the answer once there is one. The relay asks again after a break in the connection, and
    /// nothing may be done twice.
    typealias Taken = [(id: String, answer: String?)]

    private struct State {
        var account: Account
        /// Whether the owner lets AIs call in.
        var isOpen: Bool
        var network: Network
        /// The AIs that signed in, and the one that asks to.
        var signIns: SignIns

        /// Whether the relay can reach this phone, or why not.
        var relay = "connecting"
        /// Whether the phone lets itself be operated, or why not.
        var phone = "checking"
        /// How many commands were done, and whether there is one right now.
        var calls = 0, isBusy = false
        /// How often an AI connected to the address. An older relay doesn't tell, and it can get lost.
        var hellos = 0
        /// When the last one was done, or else this started.
        var used = Date()
        /// When the relay was last heard of. The clock on the wall: others stand still while the phone sleeps.
        var heard = Date.distantPast

        /// For `work`: commands, and whether to look first if the phone can be reached. However often that is asked for
        /// meanwhile, it is done once more.
        var jobs: [Job] = [], mustLook = true
        /// The command that is being done.
        var doing: Task<Reply, Never>?
        /// For `talk`: the id of a command with its answer, or an answer about a sign-in; and whether something is another
        /// way than before, so that the connection must be looked at.
        var answers: [(id: String, text: String)] = [], isKicked = false
    }

    private let state: Mutex<State>
    /// One for each of the two that wait: `work` and `talk`.
    private let todo = Bell(), said = Bell()

    init(_ account: Account, _ signIns: SignIns, _ network: Network, isOpen: Bool) {
        state = Mutex(State(account: account, isOpen: isOpen, network: network, signIns: signIns))
    }

    /// Starts to answer calls. `isOpen`: as in `letIn`.
    static func start(_ account: Account, _ phone: Operated, _ history: History, _ signIns: SignIns, _ network: Network, isOpen: Bool) -> Line {
        let line = Line(account, signIns, network, isOpen: isOpen)
        Task.detached(priority: .userInitiated) { await line.work(phone, history) }
        Task.detached(priority: .userInitiated) { await line.talk() }
        return line
    }

    /// The phone woke up, or `network` may be another one: look at once whether both connections still work.
    func moved(_ network: Network?) {
        state.withLock {
            $0.network = network ?? $0.network
            $0.mustLook = true
            // A phone that lies there wakes every few seconds; a word to the relay each time would cost battery.
            if network != nil || -$0.heard.timeIntervalSinceNow > 25 { $0.isKicked = true }
        }
        todo.ring()
        said.ring()
    }

    /// The owner wants to talk with an AI. The relay has no part in it, but in the history it stands with the rest.
    func siri() {
        let from = JSON(["client": "Siri", "session": "siri", "lasting": false])
        state.withLock { $0.jobs.append(Job(id: "", tool: Tools.talk, args: JSON(nil), from: from, end: .now + rest)) }
        todo.ring()
    }

    /// Lets AIs call in, or not: then they hear so at once, and what they have asked for stops. The way to the phone stays
    /// open either way, as a new one can't be had everywhere.
    func letIn(_ isOpen: Bool) {
        state.withLock {
            guard $0.isOpen != isOpen else { return }
            ($0.isOpen, $0.isKicked) = (isOpen, true)
            if !isOpen { $0.doing?.cancel() }
        }
        said.ring()
    }

    /// The owner's answer to the AI that asks to sign in: the number they tapped, or none for a no.
    func tap(_ number: String?) {
        state.withLock { state in state.signIns.tap(number).map { state.answers.append(("", $0)) } }
        said.ring()
    }

    /// The owner takes away the access of an AI that signed in. Its next command is refused.
    func remove(_ grant: String) { state.withLock { $0.signIns.remove(grant) } }

    /// Another key: the old address stops working.
    func change(_ account: Account) {
        state.withLock { ($0.account, $0.isKicked) = (account, true) }
        said.ring()
    }

    /// The owner switched everything off. AIs hear so at once, and the phone is left in peace; that may take a second. This is
    /// the end of the line; the process ends after it.
    func close() {
        letIn(false)
        let end = Moment.now + .seconds(1)
        while state.withLock({ $0.relay == "ready" || $0.isBusy }), Moment.now < end { usleep(10_000) }
    }

    /// How long there has been no command, in seconds.
    var idle: Int { state.withLock { $0.isBusy ? 0 : max(0, Int(-$0.used.timeIntervalSinceNow)) } }

    /// For the app's screen.
    var status: [String: Any] {
        state.withLock {
            $0.signIns.shown().merging(["relay": $0.relay, "phone": $0.phone, "calls": $0.calls, "hellos": $0.hellos, "network": $0.network.rawValue]) { $1 }
        }
    }

    // MARK: commands

    private enum Turn {
        case look, rest, job(Job)
    }

    /// What to do next. `again`: when to look again for a way to the phone. `rest`: when to let its services rest.
    private func turn(again: Moment?, rest: Moment?) async -> Turn {
        while true {
            // Looks first, as a command needs a connection that works.
            let next = state.withLock { state -> Turn? in
                defer { state.mustLook = false }
                return state.mustLook ? .look : state.jobs.isEmpty ? nil : .job(state.jobs.removeFirst())
            }
            if let next { return next }
            if let again, .now >= again { return .look }
            if let rest, .now >= rest { return .rest }
            await todo.wait(until: [again, rest].compactMap(\.self).min())
        }
    }

    /// One command after the other: the phone has one screen.
    private func work(_ phone: Operated, _ history: History) async {
        var again: Moment?, quiet: Moment?
        // How often in vain, on this network.
        var tries = 0, on = Network.none
        var last: String?
        while true {
            let turn = await turn(again: again, rest: quiet)
            let network = state.withLock(\.network)
            // Without a network it is tried often: see `pause`.
            phone.search = network == .none ? 1 : 20
            switch turn {
            case .rest:
                phone.rest()
                quiet = nil
            case .look:
                var why: String?
                do { try await phone.check() } catch { why = "\(error)" }
                await phone.unread()
                if why == nil || network != on { tries = 0 }
                on = network
                again = nil
                if let why, !(why == Reason.onMobile && network == .mobile) { // else until the phone is on another one
                    tries += 1
                    again = .now + Self.pause(network, tries)
                }
                state.withLock { $0.phone = why ?? "ready" }
            case .job(let job):
                state.withLock { $0.isBusy = true }
                let at = Date(), start = Moment.now
                phone.did = Tools.describe(job.tool, job.args)
                // What one conversation was shown is not what another one counts in. Those that don't name themselves may
                // come with another connection each time, so they are told apart by the client.
                let who = job.from[job.from["lasting"].bool == true ? "session" : "client"].string
                if last != who {
                    phone.forget()
                    last = who
                }
                // The AI may have given up on it, and be doing something else by now.
                let reply = start > job.end ? Reply(failed: "not run, because it had to wait too long.") : await done(phone, job)
                await phone.unread()
                quiet = .now + PhoneCore.rest
                if reply.isError { again = .now }
                let answer = written(["id": job.id, "text": reply.text, "image": reply.image?.base64EncodedString() ?? NSNull(), "error": reply.isError])
                state.withLock { $0.answers.append((job.id, answer)) }
                said.ring()
                let call = History.call(job.tool, job.args, did: phone.did, took: .now - start, error: reply.isError, text: reply.text)
                do { try history.add(job.from, at: at, call, picture: reply.image) } catch { complain("history: \(error)") }
                state.withLock {
                    $0.calls += 1
                    ($0.isBusy, $0.used) = (false, Date())
                }
            }
        }
    }

    /// Does a command, unless the owner switches off before it is done.
    private func done(_ phone: Operated, _ job: Job) async -> Reply {
        let doing = state.withLock { state -> Task<Reply, Never>? in
            state.doing = state.isOpen ? Task { await phone.call(job.tool, job.args) } : nil
            return state.doing
        }
        let reply = await doing?.value
        state.withLock { $0.doing = nil }
        if let reply, let doing, !doing.isCancelled { return reply }
        phone.rest() // lifts a finger that is still down
        return Reply(failed: "stopped, because the user has just turned off \"MCP on\" or \"Allow control\", or closed the Unhand app.")
    }

    /// How long to wait before trying again to get in, after so many tries in vain.
    static func pause(_ network: Network, _ tries: Int) -> Duration {
        // The owner may have switched on Airplane Mode for this, and is waiting.
        network == .none && tries < 200 ? .milliseconds(150) : .milliseconds(500 << min(tries, 9))
    }

    // MARK: the relay

    private func talk() async {
        var taken = Taken()
        var pause = 1
        while true {
            while !state.withLock({ state in
                if !state.isOpen { state.relay = "off" }
                return state.isOpen
            }) { await said.wait() }
            let start = Moment.now
            let account = state.withLock(\.account)
            let why: String
            do {
                let socket = try await Self.callIn(account, bell: said)
                state.withLock { $0.relay = "ready" }
                why = await listen(account, socket, &taken)
                socket.drop()
            } catch { why = "\(error)" }
            state.withLock { $0.relay = why }
            if .now - start > .seconds(60) { pause = 1 }
            let next = Moment.now + .seconds(pause)
            pause = min(pause * 2, 60)
            while .now < next {
                if state.withLock({ state in
                    defer { state.isKicked = false }
                    return state.isKicked
                }) {
                    pause = 1
                    break
                }
                await said.wait(until: next)
            }
        }
    }

    /// Until the connection breaks; the answer is why.
    private func listen(_ account: Account, _ socket: WebSocket, _ taken: inout Taken) async -> String {
        /// When to ask whether the relay is still there, and until when it has to answer once that was asked.
        var ask = Moment.now + ping, limit: Moment?
        while true {
            let (isOpen, now, isKicked) = state.withLock { state in
                defer { state.isKicked = false }
                return (state.isOpen, state.account, state.isKicked)
            }
            guard isOpen else {
                await socket.close(code: off)
                return "off"
            }
            var say: String?
            if let heard = socket.take() {
                state.withLock { $0.heard = Date() }
                switch heard {
                case .end(let why): return why
                case .text("pong"): (ask, limit) = (.now + ping, nil)
                case .text(let text): say = take(text, &taken)
                }
            }
            if isKicked {
                if now != account { return "connecting" }
                limit = .now + pong / 2
                if let failed = await tell(socket, "ping") { return failed }
            } else if .now >= limit ?? ask {
                if limit != nil { return "no answer" }
                limit = .now + pong
                if let failed = await tell(socket, "ping") { return failed }
            }
            if let say, let failed = await tell(socket, say) { return failed }
            while let answer = state.withLock({ $0.answers.isEmpty ? nil : $0.answers.removeFirst() }) {
                if let entry = taken.firstIndex(where: { $0.id == answer.id }) { taken[entry].answer = answer.text }
                if let failed = await tell(socket, answer.text) { return failed }
            }
            await said.wait(until: limit ?? ask)
        }
    }

    /// Why it could not be said.
    private func tell(_ socket: WebSocket, _ text: String) async -> String? {
        do { try await socket.send(text, within: 30) } catch { return "\(error)" }
        return nil
    }

    /// Passes a command on. The answer, where there is one at once: for a command that is finished already, for a question
    /// about a sign-in, and for an AI whose access the owner took away.
    func take(_ text: String, _ taken: inout Taken) -> String? {
        guard let message = try? JSON(reading: Data(text.utf8)) else { return nil }
        if message["hello"].object != nil {
            state.withLock { $0.hellos += 1 }
            return nil
        }
        if message["auth"].string != nil { return state.withLock { $0.signIns.ask(message) } }
        guard let id = message["id"].string else { return nil }
        // An AI that signed in: the owner may have taken that away since. Its name is the one it signed in with.
        var from = message["from"]
        if let grant = from["grant"].string {
            guard let name = state.withLock({ $0.signIns.who(grant) }) else {
                let text = "ERROR: This AI may no longer use the phone: its owner took that away in the Unhand app. Tell the user so."
                return written(["id": id, "text": text, "image": NSNull(), "error": true])
            }
            from = JSON((from.object ?? [:]).merging(["client": name]) { $1 })
        }
        if let known = taken.first(where: { $0.id == id }) { return known.answer }
        taken.append((id, nil))
        if taken.count > 16 { taken.removeFirst() }
        guard let tool = message["tool"].string else { return nil }
        let job = Job(id: id, tool: tool, args: message["args"], from: from, end: .now + .milliseconds(Int64(clamping: message["left"].uint ?? 0)))
        state.withLock { $0.jobs.append(job) }
        todo.ring()
        return nil
    }

    static func callIn(_ account: Account, bell: Bell) async throws -> WebSocket {
        try await WebSocket.connect("\(account.relay)/phone/\(account.id)", headers: [
            ("Authorization", "Bearer \(account.secret)"), ("X-Address-Key", sha(account.key)), ("X-Platform", "ios"), ("X-App-Version", account.version), ("X-Hello", "1"), ("X-Sign-In", "1"),
        ], within: 15, bell: bell)
    }

    // MARK: for tests

    /// The commands that wait, and the answers: what they would do, and what would go to the relay.
    func waiting() -> (jobs: [(tool: String, from: JSON)], answers: [String]) {
        state.withLock { state in
            defer { (state.jobs, state.answers) = ([], []) }
            return (state.jobs.map { ($0.tool, $0.from) }, state.answers.map(\.text))
        }
    }
}
