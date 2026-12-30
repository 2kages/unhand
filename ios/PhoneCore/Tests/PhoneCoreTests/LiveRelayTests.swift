import Foundation
import PhoneBytes
import Synchronization
import Testing
@testable import PhoneCore

/// The line against the relay itself (`relay/`), which runs on this Mac:
///     cd relay && npx wrangler@4 dev --port 18787 --persist-to <a temporary folder>
///     RELAY=localhost:18787 swift test --filter LiveRelayTests
private let relay = ProcessInfo.processInfo.environment["RELAY"]

/// A phone that is only pretended.
private final class Pretended: Operated, @unchecked Sendable {
    struct Seen {
        var ran: [String] = [], checks = 0, rests = 0, unreads = 0, forgets = 0
    }
    let seen = Mutex(Seen())
    var search = 20.0, did = ""
    var why: String?

    func check() async throws {
        seen.withLock { $0.checks += 1 }
        if let why { throw Failure(why) }
    }
    func rest() { seen.withLock { $0.rests += 1 } }
    func unread() async { seen.withLock { $0.unreads += 1 } }
    func forget() { seen.withLock { $0.forgets += 1 } }
    func call(_ tool: String, _ args: JSON) async -> Reply {
        seen.withLock { $0.ran.append("\(tool) \(args["why"].string ?? "")") }
        did += " “it”"
        if args["why"].string == "slow" { do { try await Task.sleep(for: .seconds(4)) } catch { return Reply(failed: "cancelled") } }
        var reply = Reply("\(tool) done")
        if tool == "phone_screenshot" { reply.image = Data([0xFF, 0xD8, 1]) }
        return reply
    }
}

private struct Answer {
    let status: Int, body: Data, location: URL?
    var json: JSON { (try? JSON(reading: body)) ?? JSON(nil) }
    var text: String { String(decoding: body, as: UTF8.self) }
    /// Of a tool.
    var content: JSON { JSON((json["result"]["content"].value as? [Any])?.first) }
}

private final class StaysHere: NSObject, URLSessionTaskDelegate {
    func urlSession(_: URLSession, task _: URLSessionTask, willPerformHTTPRedirection _: HTTPURLResponse, newRequest _: URLRequest) async -> URLRequest? { nil }
}

/// What an AI sends. `form`: as a web page does, else JSON.
private func send(_ path: String, form: [String: String]? = nil, _ body: [String: Any]? = nil, token: String? = nil) async throws -> Answer {
    var request = URLRequest(url: path.hasPrefix("http") ? URL(string: path)! : URL(string: "http://\(relay!)\(path)")!)
    request.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
    if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
    if let form {
        var fields = URLComponents()
        fields.queryItems = form.map { URLQueryItem(name: $0, value: $1) }
        (request.httpMethod, request.httpBody) = ("POST", Data(fields.percentEncodedQuery!.replacing("+", with: "%2B").utf8))
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
    } else if let body {
        (request.httpMethod, request.httpBody) = ("POST", try JSONSerialization.data(withJSONObject: body))
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    }
    let (data, response) = try await URLSession.shared.data(for: request, delegate: StaysHere())
    let http = response as! HTTPURLResponse
    return Answer(status: http.statusCode, body: data, location: http.value(forHTTPHeaderField: "Location").flatMap { URL(string: $0) })
}

private func tool(_ name: String, _ address: String, why: String = "", token: String? = nil) async throws -> Answer {
    try await send(address, ["jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": ["name": name, "arguments": ["why": why]] as [String: Any]], token: token)
}

private func until(_ what: String, _ seconds: Double = 5, _ isSo: () -> Bool) async throws {
    let end = Date() + seconds
    while !isSo() {
        guard Date() < end else { throw Failure("not in time: \(what)") }
        try await Task.sleep(for: .milliseconds(20))
    }
}

private func random(_ count: Int) -> String { String((0..<count).map { _ in "abcdefghijklmnopqrstuvwxyz0123456789".randomElement()! }) }

@Suite(.enabled(if: relay != nil)) struct LiveRelayTests {
    let place = URL.temporaryDirectory.appending(path: "unhand-live-\(UUID())")
    private let phone = Pretended()
    let account = Account(relay: "ws://\(relay ?? "")", id: random(10), secret: random(40), key: random(16), version: "1.0+1")
    var address: String { "/mcp/\(account.id)\(account.key)" }

    private func start(_ account: Account? = nil, isOpen: Bool = true) async throws -> Line {
        try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        let line = Line.start(account ?? self.account, phone, History(place: place.appending(path: "history")), SignIns(place.appending(path: "signins.json")), .wifi, isOpen: isOpen)
        if isOpen { try await until("the line is up") { line.status["relay"] as? String == "ready" } }
        return line
    }

    @Test func commandsAndTheirAnswers() async throws {
        defer { try? FileManager.default.removeItem(at: place) }
        let line = try await start()
        try await until("looked at the phone") { line.status["phone"] as? String == "ready" }
        #expect(try await send(address, ["jsonrpc": "2.0", "id": 1, "method": "initialize", "params": ["protocolVersion": "2025-06-18", "capabilities": [:] as [String: Any], "clientInfo": ["name": "x", "version": "1"]] as [String: Any]]).status == 200)
        try await until("the hello") { line.status["hellos"] as? Int == 1 }
        let answer = try await tool("phone_read", address, why: "look")
        #expect(answer.content["text"].string == "phone_read done" && answer.json["result"]["isError"].bool == false)
        let shot = try await tool("phone_screenshot", address)
        let picture = JSON((shot.json["result"]["content"].value as? [Any])?.last)
        #expect(picture["data"].string == Data([0xFF, 0xD8, 1]).base64EncodedString() && picture["mimeType"].string == "image/jpeg")
        // Eight at once run one after the other, and each answer goes to its own call.
        let ran = await withTaskGroup(of: Bool.self) { group in
            for n in 0..<8 { group.addTask { (try? await tool(n % 2 == 0 ? "phone_read" : "phone_apps", address, why: "\(n)"))?.content["text"].string == (n % 2 == 0 ? "phone_read done" : "phone_apps done") } }
            return await group.reduce(true) { $0 && $1 }
        }
        #expect(ran)
        try await until("counted") { line.status["calls"] as? Int == 10 }
        #expect(phone.seen.withLock { $0.ran.count } == 10 && phone.seen.withLock { $0.forgets } == 1)
        let written = try History.listed(place.appending(path: "history")).map { try String(contentsOf: $0.appending(path: History.calls), encoding: .utf8) }.joined()
        #expect(written.split(separator: "\n").count == 10 && written.contains(#""did":"Read the screen “it”""#) && written.contains(#""picture":""#))
        line.close()
        #expect(line.status["relay"] as? String == "off")
    }

    @Test func switchingOffStopsWhatRunsAndTellsTheAI() async throws {
        defer { try? FileManager.default.removeItem(at: place) }
        let line = try await start()
        async let slow = tool("phone_read", address, why: "slow")
        try await until("runs") { !phone.seen.withLock(\.ran).isEmpty }
        let start = Date()
        line.close()
        #expect(-start.timeIntervalSinceNow < 1)
        // The relay heard the goodbye with its code, else it would wait for the phone to come back.
        #expect(try await slow.content["text"].string?.contains("has switched it off") == true)
        #expect(try await tool("phone_read", address).content["text"].string?.contains("has switched it off") == true)
        #expect(-start.timeIntervalSinceNow < 3)
        #expect(phone.seen.withLock(\.rests) >= 1 && line.status["calls"] as? Int == 1)
        line.letIn(true)
        try await until("up again") { line.status["relay"] as? String == "ready" }
        #expect(try await tool("phone_read", address).content["text"].string == "phone_read done")
        line.close()
    }

    @Test func nothingRunsTwiceAfterABreak() async throws {
        defer { try? FileManager.default.removeItem(at: place) }
        let line = try await start()
        async let slow = tool("phone_read", address, why: "slow")
        try await until("runs") { !phone.seen.withLock(\.ran).isEmpty }
        // The same phone calls in a second time: the relay ends the first connection, and the line calls in again.
        let other = try await Line.callIn(account, bell: Bell())
        try await until("broken") { line.status["relay"] as? String != "ready" }
        other.drop()
        try await until("back") { line.status["relay"] as? String == "ready" }
        #expect(try await slow.content["text"].string == "phone_read done")
        #expect(phone.seen.withLock(\.ran) == ["phone_read slow"])
        line.close()
    }

    @Test func anotherKeyEndsTheOldAddress() async throws {
        defer { try? FileManager.default.removeItem(at: place) }
        let line = try await start()
        let new = Account(relay: account.relay, id: account.id, secret: account.secret, key: random(16), version: "1")
        line.change(new)
        try await Task.sleep(for: .milliseconds(200))
        try await until("up again") { line.status["relay"] as? String == "ready" }
        #expect(try await tool("phone_read", address).status == 404)
        #expect(try await tool("phone_read", "/mcp/\(new.id)\(new.key)").content["text"].string == "phone_read done")
        // Somebody else with this id is not let in.
        await #expect(throws: (any Error).self) { try await Line.callIn(Account(relay: account.relay, id: account.id, secret: random(40), key: random(16), version: "1"), bell: Bell()) }
        // A look after a change of networks: the relay answers the ping, and the line stays up.
        line.moved(.mobile)
        try await Task.sleep(for: .seconds(6))
        #expect(line.status["relay"] as? String == "ready" && line.status["network"] as? String == "mobile")
        line.close()
    }

    @Test func aPhoneThatCannotBeOperatedSaysWhy() async throws {
        defer { try? FileManager.default.removeItem(at: place) }
        phone.why = Reason.notPaired
        let line = try await start(isOpen: false)
        try await until("looked") { line.status["phone"] as? String == Reason.notPaired }
        #expect(line.status["relay"] as? String == "off")
        phone.why = nil
        line.moved(nil)
        try await until("looked again") { line.status["phone"] as? String == "ready" }
    }

    /// As `relay/test-signin.mjs` does it: the AI registers, the owner taps the number of the page, and the AI gets its token.
    @Test func anAISignsIn() async throws {
        defer { try? FileManager.default.removeItem(at: place) }
        let line = try await start(), base = "http://\(relay!)", back = "http://localhost:53682/callback"
        let list: [String: Any] = ["jsonrpc": "2.0", "id": 1, "method": "tools/list"]
        #expect(try await send("/mcp/\(account.id)", list).status == 401)
        let client = try #require(try await send("/register", ["client_name": "Test client", "redirect_uris": [back]]).json["client_id"].string)
        let verifier = random(43)

        /// The page, and the way back once the owner has tapped `number(shown)`.
        let ask = { (number: @escaping (String) -> String?) async throws -> URL? in
            var page = URLComponents(string: "\(base)/authorize")!
            page.queryItems = ["response_type": "code", "client_id": client, "redirect_uri": back, "code_challenge": challenge(verifier), "code_challenge_method": "S256", "resource": "\(base)/mcp/\(account.id)"].map { URLQueryItem(name: $0, value: $1) }
            let html = try await send(page.string!).text
            var form: [String: String] = [:]
            for field in html.matches(of: try Regex(#"<input type="hidden" name="([^"]*)" value="([^"]*)">"#)) {
                form[String(field[1].substring!)] = String(field[2].substring!).replacing(try Regex(#"&#(\d+);"#)) { String(UnicodeScalar(UInt32($0[1].substring!)!)!) }
            }
            let shown = try #require(form["number"]), sent = form
            async let answer = send("/authorize", form: sent)
            try await until("the phone asks") { (JSON(line.status)["asking"]["numbers"].value as? [String])?.contains(shown) == true }
            let asking = JSON(line.status)["asking"]
            #expect(asking["name"].string == "Test client" && asking["host"].string == "localhost" && asking["sure"].bool == false)
            line.tap(number(shown))
            return try await answer.location
        }
        #expect(try await ask { _ in nil } == nil)
        #expect(try await ask { $0 == "55" ? "56" : "55" } == nil)
        let landed = try #require(try await ask { $0 })
        let code = try #require(URLComponents(url: landed, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "code" }?.value)
        let trade = ["grant_type": "authorization_code", "code": code, "code_verifier": verifier, "client_id": client, "redirect_uri": back]
        let token = try #require(try await send("/token", form: trade).json["access_token"].string)
        #expect(try await send("/mcp/\(account.id)", list, token: token).status == 200)
        #expect(try await tool("phone_read", "/mcp/\(account.id)", token: token).content["text"].string == "phone_read done")
        let grants = try #require(line.status["grants"] as? [[String: Any]])
        #expect(grants.count == 1 && grants[0]["name"] as? String == "Test client" && grants[0]["grant"] as? String == sha(token))
        let kept = try String(contentsOf: place.appending(path: "history").appending(path: History.listed(place.appending(path: "history"))[0].lastPathComponent).appending(path: History.calls), encoding: .utf8)
        #expect(kept.contains(#""client":"Test client""#))
        // The owner takes it away again.
        line.remove(sha(token))
        #expect(try await send("/mcp/\(account.id)", list, token: token).status == 401)
        // The code a second time.
        #expect(try await send("/token", form: trade).status == 400)
        line.close()
    }
}
