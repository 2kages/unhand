import Foundation

/// The Rust core (`core/src/ffi.rs`): one request, one answer, both JSON.
enum Core {
    struct Failure: Error { let why: String }

    /// Some take minutes: from the main thread use `ask`.
    @discardableResult
    static func call(_ what: String, _ with: [String: Any] = [:]) throws -> [String: Any] {
        let request = try JSONSerialization.data(withJSONObject: with.merging(["do": what]) { $1 })
        guard let raw = phonecore(String(decoding: request, as: UTF8.self)) else { throw Failure(why: "crashed") }
        defer { phonecore_free(raw) }
        let answer = try JSONSerialization.jsonObject(with: Data(bytes: raw, count: strlen(raw))) as? [String: Any] ?? [:]
        if let why = answer["error"] as? String { throw Failure(why: why) }
        return answer
    }

    @discardableResult
    static func ask(_ what: String, _ with: [String: Any] = [:]) async throws -> [String: Any] {
        try await withCheckedThrowingContinuation { told in
            DispatchQueue.global(qos: .userInitiated).async { told.resume(with: Result { try call(what, with) }) }
        }
    }
}
