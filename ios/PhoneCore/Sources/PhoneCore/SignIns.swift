// AIs that sign in at the relay instead of having the address with the key (`docs/protocol.md`, "Signing in"). All of it is
// decided and kept here, on the phone: who asks, the codes, and the list of AIs the owner let in. The relay only passes on.
import CryptoKit
import Foundation

struct SignIns {
    /// From the owner's tap until the AI has fetched its token.
    private static let patience = 60.0

    /// The AI that waits for the owner's answer. The clock on the wall, as in `Line`: others stand still while the phone sleeps.
    private struct Asking {
        /// Of the relay's question.
        let id: String
        /// The number on the AI's sign-in page, and the ones the owner chooses from.
        let number: String, numbers: [String]
        let client: JSON, redirect: String, challenge: String
        let until: Date
    }

    private struct Code {
        let client: JSON, redirect: String, challenge: String
        let until: Date
        /// What it was traded for.
        var grant: String?
    }

    /// Where the list is kept.
    let file: URL
    private var asking: Asking?
    /// SHA-256 of a code → what it was made for.
    private var codes: [String: Code] = [:]
    /// SHA-256 of a token → `{ client, since }`. This is the list the owner sees, and takes from.
    private var grants: [String: Any]

    /// `file`: where the list of AIs is kept. Without it nobody has signed in yet.
    init(_ file: URL) {
        self.file = file
        grants = (try? Data(contentsOf: file)).flatMap { try? JSON(reading: $0).object } ?? [:]
    }

    /// A question of the relay (`auth`), and what goes back at once. To `approve` the owner answers later, with `tap`; what
    /// goes back then is the no for the AI that asked before, as a newer request takes the place of an older one.
    mutating func ask(_ message: JSON) -> String? {
        guard let id = message["id"].string, let what = message["auth"].string else { return nil }
        let text = { (key: String) in message[key].string ?? "" }
        let now = Date()
        codes = codes.filter { $0.value.until > now }
        switch what {
        case "check":
            return written(["id": id, "ok": grants[text("grant")] != nil])
        case "approve" where text("number").utf8.count == 2:
            let before = asking
            asking = Asking(id: id, number: text("number"), numbers: Self.among(text("number")), client: message["client"], redirect: text("redirect"), challenge: text("challenge"), until: now + Double(message["left"].uint ?? 0) / 1000)
            return before.map { Self.no($0.id) }
        case "token":
            return token(text("code"), verifier: text("verifier"), client: text("client"), redirect: text("redirect")).map { written(["id": id, "token": $0]) } ?? Self.no(id)
        default:
            return Self.no(id)
        }
    }

    /// The owner's answer to the AI that asks: the number they tapped, or none for a no. Only the number on that AI's page
    /// lets it in: whoever taps it has the page before them, and not a request that somebody else started with the same
    /// address. What goes back to the relay; nothing if nobody asks.
    mutating func tap(_ number: String?) -> String? {
        guard let asking else { return nil }
        self.asking = nil
        let now = Date()
        guard number == asking.number, now <= asking.until else { return Self.no(asking.id) }
        let code = Self.random(40)
        codes[sha(code)] = Code(client: asking.client, redirect: asking.redirect, challenge: asking.challenge, until: now + Self.patience)
        return written(["id": asking.id, "code": code])
    }

    /// The AI trades its code for a token. Nothing: the code is not good, and it is spent.
    private mutating func token(_ code: String, verifier: String, client: String, redirect: String) -> String? {
        let key = sha(code)
        guard let entry = codes[key] else { return nil }
        // A code is good once. Whoever comes with it again may have stolen it, so the first one loses the token too.
        if let grant = entry.grant {
            remove(grant)
            return nil
        }
        let proof = Data(SHA256.hash(data: Data(verifier.utf8))).base64EncodedString().replacing("+", with: "-").replacing("/", with: "_").replacing("=", with: "")
        guard entry.client["id"].string == client, entry.redirect == redirect, proof == entry.challenge else {
            codes[key] = nil
            return nil
        }
        let token = Self.random(40), grant = sha(token)
        codes[key]?.grant = grant
        grants[grant] = ["client": entry.client.value ?? NSNull(), "since": Int(Date().timeIntervalSince1970)]
        save()
        return token
    }

    /// The name of the AI that has this grant. nil: its command must not run.
    func who(_ grant: String) -> String? { JSON(grants)[grant]["client"]["name"].string }

    /// The owner takes an AI's access away.
    mutating func remove(_ grant: String) {
        if grants.removeValue(forKey: grant) != nil { save() }
    }

    /// For the app's screen: the AI that asks, with the numbers to choose from, and those that signed in, the newest first.
    mutating func shown() -> [String: Any] {
        // The relay has given up on it by then.
        if let asking, asking.until < Date() { self.asking = nil }
        let about = { (client: JSON) -> [String: Any] in
            ["name": client["name"].string ?? "", "host": client["host"].string ?? "", "sure": client["sure"].bool == true]
        }
        let since = { (kept: Any) in JSON(kept)["since"].uint ?? 0 }
        return [
            "asking": asking.map { about($0.client).merging(["numbers": $0.numbers]) { $1 } } ?? NSNull(),
            "grants": grants.sorted { (since($1.value), $0.key) < (since($0.value), $1.key) }.map { grant, kept in
                about(JSON(kept)["client"]).merging(["grant": grant, "since": since(kept)]) { $1 }
            },
        ]
    }

    /// Whole, whenever this stops. If it can't be written, the AIs that came since have to sign in again after the next start.
    private func save() {
        do { try Data(written(grants).utf8).write(to: file, options: .atomic) } catch { complain("sign-ins: \(error)") }
    }

    private static func no(_ id: String) -> String { written(["id": id, "error": true]) }

    /// From the system's secure random numbers.
    private static func random(_ length: Int) -> String { String((0..<length).map { _ in "abcdefghijklmnopqrstuvwxyz0123456789".randomElement()! }) }

    /// The number on the AI's page among two others, in order.
    private static func among(_ number: String) -> [String] {
        var all: Set = [number]
        while all.count < 3 { all.insert(String(Int.random(in: 10..<100))) }
        return all.sorted()
    }
}
