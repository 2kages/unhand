import Foundation
import PhoneBytes
import Testing
@testable import PhoneCore

@Test func saysWhoCallsIn() async throws {
    let relay = try Listener()
    let account = Account(relay: "ws://127.0.0.1:\(relay.port)", id: "me", secret: "s", key: "k", version: "1.0+45")
    let answer = Task { try await Line.callIn(account, bell: Bell()) }
    let (caller, _) = try await relay.accept()
    var request = ""
    while !request.contains("\r\n\r\n") { request += String(decoding: try await caller.read(upTo: 2048), as: UTF8.self).lowercased() }
    try await caller.write(Data("HTTP/1.1 400 Bad Request\r\nContent-Length: 0\r\n\r\n".utf8))
    await #expect(throws: (any Error).self) { try await answer.value }
    #expect(request.hasPrefix("get /phone/me "))
    // SHA-256 of "k"
    for line in ["authorization: bearer s", "x-address-key: 8254c329a92850f6d539dd376f4816ee2764517da5e0235514af433164480d7a", "x-platform: ios", "x-app-version: 1.0+45", "x-hello: 1", "x-sign-in: 1"] { // gitleaks:allow
        #expect(request.contains("\(line)\r\n"))
    }
}

/// A line that nobody listens on.
private func line(_ file: URL) -> Line {
    Line(Account(relay: "ws://x", id: "me", secret: "s", key: "k", version: "1"), SignIns(file), .wifi, isOpen: true)
}

@Test func countsTheAIsThatConnect() {
    let line = line(URL(filePath: "/nowhere/signins.json"))
    var taken = Line.Taken()
    for _ in 0..<2 { #expect(line.take(#"{"hello":{"client":"Claude"}}"#, &taken) == nil) }
    #expect(line.status["hellos"] as? Int == 2 && line.status["calls"] as? Int == 0)
    #expect(taken.isEmpty && line.waiting().jobs.isEmpty, "a hello is not a command")
}

/// An AI signs in by the owner's tap, and its commands run under the name it signed in with, until the owner takes that away.
@Test func runsWhatASignedInAIAsksUntilTheOwnerSaysNo() throws {
    let file = URL.temporaryDirectory.appending(path: "unhand-line-\(UUID()).json")
    defer { try? FileManager.default.removeItem(at: file) }
    let line = line(file), verifier = "a-verifier-of-at-least-forty-three-characters"
    var taken = Line.Taken()
    let approve: [String: Any] = ["id": "a", "auth": "approve", "number": "76", "left": 120_000, "redirect": "https://claude.ai/back", "challenge": challenge(verifier),
                                  "client": ["id": "https://claude.ai/client", "name": "Claude", "host": "claude.ai", "sure": true] as [String: Any]]
    #expect(line.take(written(approve), &taken) == nil)
    #expect(JSON(line.status)["asking"]["name"].string == "Claude")
    line.tap("76")
    var answer = try JSON(reading: Data(#require(line.waiting().answers.first).utf8))
    #expect(line.status["asking"] is NSNull)
    let trade = ["id": "t", "auth": "token", "code": try #require(answer["code"].string), "verifier": verifier, "client": "https://claude.ai/client", "redirect": "https://claude.ai/back"]
    answer = try JSON(reading: Data(#require(line.take(written(trade), &taken)).utf8))
    let grant = sha(try #require(answer["token"].string))
    #expect((line.status["grants"] as? [[String: Any]])?.first?["grant"] as? String == grant)

    let command = { (id: String, grant: String) in
        written(["id": id, "tool": "phone_read", "args": [:] as [String: Any], "left": 50_000, "from": ["client": "whatever it says", "session": "s", "lasting": false, "grant": grant] as [String: Any]])
    }
    #expect(line.take(command("1", grant), &taken) == nil)
    #expect(line.waiting().jobs.map(\.from["client"].string) == ["Claude"])
    // Somebody the owner never let in, and then the same AI after the owner took its access away.
    let refused = try #require(line.take(command("2", String(repeating: "0", count: 64)), &taken))
    #expect(refused.contains(#""error":true"#) && refused.contains("may no longer use the phone"))
    line.remove(grant)
    #expect(try #require(line.take(command("3", grant), &taken)).contains(#""error":true"#))
    #expect(line.waiting().jobs.isEmpty, "nothing of it runs")
    // The address with the key works beside it, as before.
    #expect(line.take(#"{"id":"4","tool":"phone_read","args":{},"left":50000,"from":{"client":"ChatGPT","session":"c","lasting":true}}"#, &taken) == nil)
    #expect(line.waiting().jobs.map(\.from["client"].string) == ["ChatGPT"])
}

@Test func triesOftenWithoutANetwork() {
    #expect(Line.pause(.none, 5) == .milliseconds(150))
    #expect(Line.pause(.wifi, 1) == .milliseconds(1000))
    #expect(Line.pause(.wifi, 20) == .milliseconds(256_000))
}
