import CryptoKit
import Foundation
import Testing
@testable import PhoneCore

private let verifier = "a-verifier-of-at-least-forty-three-characters"

/// `#expect` can't call what changes a value.
private final class Kept {
    private var all: SignIns
    init(_ file: URL) { all = SignIns(file) }
    func ask(_ message: JSON) -> String? { all.ask(message) }
    func tap(_ number: String?) -> String? { all.tap(number) }
    func shown() -> [String: Any] { all.shown() }
    func who(_ grant: String) -> String? { all.who(grant) }
    func remove(_ grant: String) { all.remove(grant) }
}

func challenge(_ verifier: String) -> String {
    Data(SHA256.hash(data: Data(verifier.utf8))).base64EncodedString().replacing("+", with: "-").replacing("/", with: "_").replacing("=", with: "")
}

private func approve(_ id: String, _ number: String, left: Int = 120_000) -> JSON {
    JSON(["id": id, "auth": "approve", "number": number, "left": left, "redirect": "https://claude.ai/back", "challenge": challenge(verifier),
          "client": ["id": "https://claude.ai/client", "name": "Claude", "host": "claude.ai", "sure": true] as [String: Any]])
}

private func trade(_ all: Kept, _ code: String, _ verifier: String) throws -> JSON {
    let question = JSON(["id": "t", "auth": "token", "code": code, "verifier": verifier, "client": "https://claude.ai/client", "redirect": "https://claude.ai/back"])
    return try JSON(reading: Data(#require(all.ask(question)).utf8))
}

/// The owner taps the number of the page: a code, as the relay's answer to the AI.
private func letIn(_ all: Kept) throws -> String {
    #expect(all.ask(approve("a", "76")) == nil, "the answer waits for the owner")
    let asking = JSON(all.shown())["asking"]
    #expect(asking["name"].string == "Claude" && asking["host"].string == "claude.ai" && asking["sure"].bool == true)
    let numbers = try #require(asking["numbers"].value as? [String])
    #expect(numbers.count == 3 && numbers.contains("76") && numbers == numbers.sorted() && Set(numbers).count == 3)
    let answer = try JSON(reading: Data(#require(all.tap("76")).utf8))
    #expect(answer["id"].string == "a")
    #expect(all.shown()["asking"] is NSNull)
    return try #require(answer["code"].string)
}

private func file() -> URL { URL.temporaryDirectory.appending(path: "unhand-signins-\(UUID()).json") }

@Test func theRightNumberLetsAnAIInAndTheOwnerTakesItAway() throws {
    let file = file()
    defer { try? FileManager.default.removeItem(at: file) }
    var all = Kept(file)
    let code = try letIn(all)
    let token = try #require(trade(all, code, verifier)["token"].string)
    #expect(token.count == 40 && token.allSatisfy { "abcdefghijklmnopqrstuvwxyz0123456789".contains($0) })
    let grant = sha(token), check = JSON(["id": "c", "auth": "check", "grant": grant])
    #expect(all.who(grant) == "Claude")
    #expect(all.ask(check) == #"{"id":"c","ok":true}"#)
    #expect((all.shown()["grants"] as? [[String: Any]])?.first?["grant"] as? String == grant)
    // It is still there after a new start, and the token itself is kept nowhere.
    #expect(try !String(contentsOf: file, encoding: .utf8).contains(token))
    all = Kept(file)
    #expect(all.who(grant) == "Claude")
    all.remove(grant)
    #expect(all.who(grant) == nil)
    #expect(all.ask(check) == #"{"id":"c","ok":false}"#)
    #expect(Kept(file).who(grant) == nil)
}

@Test func nothingElseLetsAnybodyIn() throws {
    let file = file()
    defer { try? FileManager.default.removeItem(at: file) }
    let all = Kept(file)
    for wrong in ["77", nil] {
        #expect(all.ask(approve("a", "76")) == nil)
        #expect(all.tap(wrong) == #"{"error":true,"id":"a"}"#)
        #expect(all.tap("76") == nil, "nobody asks any more")
    }
    // A newer request takes the place of the one before.
    #expect(all.ask(approve("a", "76")) == nil)
    #expect(all.ask(approve("b", "41")) == #"{"error":true,"id":"a"}"#)
    #expect(all.tap("76") == #"{"error":true,"id":"b"}"#)
    // Too late for the relay: gone from the screen.
    #expect(all.ask(approve("a", "76", left: 0)) == nil)
    usleep(5000)
    #expect(all.shown()["asking"] is NSNull)
    // Not the one who asked: the code is spent.
    var code = try letIn(all)
    #expect(try trade(all, code, "another-verifier-of-at-least-forty-three-chars")["error"].bool == true)
    #expect(try trade(all, code, verifier)["error"].bool == true)
    // A code that comes a second time may be stolen: the token it gave is taken away.
    code = try letIn(all)
    let token = try #require(trade(all, code, verifier)["token"].string)
    #expect(try trade(all, code, verifier)["error"].bool == true)
    #expect(all.who(sha(token)) == nil)
    #expect((all.shown()["grants"] as? [Any])?.isEmpty == true)
    #expect(all.ask(JSON(["id": "x", "auth": "something new"])) == #"{"error":true,"id":"x"}"#)
}

/// The list as the Rust core wrote it, which a phone in use already has.
@Test func readsTheListOfTheCoreBefore() throws {
    let file = file()
    defer { try? FileManager.default.removeItem(at: file) }
    try Data(#"{"aa":{"client":{"host":"claude.ai","id":"https://claude.ai/client","name":"Claude","sure":true},"since":1767139200},"bb":{"client":{"host":"localhost","id":"r.x","name":"Codex","sure":false},"since":1767139300}}"#.utf8).write(to: file)
    let all = Kept(file)
    let shown = try #require(all.shown()["grants"] as? [[String: Any]]).map(written)
    #expect(shown == [#"{"grant":"bb","host":"localhost","name":"Codex","since":1767139300,"sure":false}"#, #"{"grant":"aa","host":"claude.ai","name":"Claude","since":1767139200,"sure":true}"#])
}
