import Foundation

/// A call to this phone's own address, as an AI makes it.
enum AddressCall {
    /// The relay takes the client of a call from this, and so it stands in the history.
    static let client = "Unhand"
    /// Its name until the app was renamed. It stands in the history of whoever had the app before.
    static let formerClient = "PhoneConnector"

    /// Has the button called `name` pressed. The answer: why it failed.
    static func press(_ name: String, at address: String) async -> String? {
        var request = URLRequest(url: URL(string: address)!, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.allHTTPHeaderFields = ["Content-Type": "application/json", "Accept": "application/json, text/event-stream", "User-Agent": client]
        request.httpBody = try? JSONSerialization.data(withJSONObject: [
            "jsonrpc": "2.0", "id": 1, "method": "tools/call",
            "params": ["name": "phone_touch", "arguments": ["action": "tap", "text": name, "why": String(localized: .testWhy)]],
        ])
        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            let result = (try JSONSerialization.jsonObject(with: data) as? [String: Any])?["result"] as? [String: Any]
            guard result?["isError"] as? Bool != false else { return nil }
            let text = (result?["content"] as? [[String: Any]])?.first?["text"] as? String
            return text.map(reason) ?? String(localized: .testOddAnswer)
        } catch { return error.localizedDescription }
    }

    /// An answer is written for an AI, with the screen in the lines after the first.
    static func reason(in answer: String) -> String {
        let line = answer.components(separatedBy: "\n")[0]
        return line.hasPrefix("ERROR: ") ? String(line.dropFirst(7)) : line
    }
}
