import Foundation
import PhoneBytes
import PhoneImage
import Synchronization

private let line = Mutex<Line?>(nil)
private let offer = Mutex<Offer?>(nil)

/// The one function the app and its extension call: a request and an answer, both of what JSON can hold. It may take long, and the
/// thread that calls waits. Throws a `Failure`, whose words tell the app what is wrong.
public func call(_ what: String, _ with: [String: Any] = [:]) throws -> [String: Any] {
    do {
        // Through JSON, so that numbers and yes or no are the same kind of value whoever made them.
        let request = try JSON(reading: JSONSerialization.data(withJSONObject: with))
        return try JSON(reading: JSONSerialization.data(withJSONObject: run(what, request))).object ?? [:]
    } catch { throw error as? Failure ?? Failure("\(error)") }
}

private func run(_ what: String, _ a: JSON) throws -> [String: Any] {
    func text(_ key: String) throws -> String {
        guard let text = a[key].string else { throw Failure("\(key) missing") }
        return text
    }
    func data(_ key: String) throws -> Data {
        guard let data = Data(base64Encoded: try text(key)) else { throw Failure("\(key) is no Base64") }
        return data
    }
    func account() throws -> Account { try Account(relay: text("relay"), id: text("id"), secret: text("secret"), key: text("key"), version: a["version"].string ?? "1.0.0") }
    func network() throws -> Network { Network(rawValue: try text("network")) ?? .none }
    func started() throws -> Line {
        guard let line = line.withLock({ $0 }) else { throw Failure("not started") }
        return line
    }
    switch what {
    // In the extension: operate the phone for whoever calls at the account's address, if they may (`open`). `history`: a folder.
    // `signins`: the file with the AIs that signed in.
    case "start":
        let phone = Phone(Route(pairing: try data("pairing"))), history = History(place: URL(filePath: try text("history")))
        let new = try Line.start(account(), phone, history, SignIns(URL(filePath: text("signins"))), network(), isOpen: a["open"].bool == true)
        line.withLock { $0 = new }
    case "stop": try started().close()
    case "account": try started().change(account())
    case "let_in": try started().letIn(a["open"].bool == true)
    case "status": return try started().status
    case "idle": return ["seconds": try started().idle]
    case "woke": try started().moved(nil)
    case "talk": try started().siri()
    // The owner's answer to an AI that asks to sign in: the `number` they tapped, or none for a no.
    case "tap": try started().tap(a["number"].string)
    case "remove": try started().remove(text("grant"))
    case "network": try started().moved(network())
    // In the app: pair the phone with itself.
    case "offer":
        let new = try Offer(text("name"))
        offer.withLock { old in
            old?.stop()
            old = new
        }
        return ["service": new.service, "port": Int(new.port), "txt": new.txt]
    case "accept":
        guard let offer = offer.withLock({ $0 }) else { throw Failure("no offer") }
        return ["pairing": try wait { try await offer.accept() }.base64EncodedString()]
    case "withdraw":
        offer.withLock { old in
            old?.stop()
            old = nil
        }
    // In the app: bring Apple's developer image onto the phone.
    case "image_request":
        let phone = Phone(Route(pairing: try data("pairing"))), folder = URL(filePath: try text("folder"))
        return ["request": try wait { try await Ddi.request(phone, folder: folder) }?.base64EncodedString() ?? NSNull()]
    case "image_install":
        let phone = Phone(Route(pairing: try data("pairing"))), folder = URL(filePath: try text("folder")), answer = try data("answer")
        try wait { try await Ddi.install(phone, folder: folder, answer: answer) }
    default: throw Failure("unknown: \(what)")
    }
    return [:]
}

/// Holds the thread until `work` is done.
private func wait<T: Sendable>(_ work: @escaping @Sendable () async throws -> T) throws -> T {
    let done = DispatchSemaphore(value: 0), result = Mutex<Result<T, Error>?>(nil)
    Task.detached(priority: .userInitiated) {
        let now: Result<T, Error>
        do { now = .success(try await work()) } catch { now = .failure(error) }
        result.withLock { $0 = now }
        done.signal()
    }
    done.wait()
    return try result.withLock { $0! }.get()
}
