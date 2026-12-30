import Foundation

/// Messages as property lists, each after its length in four bytes, big end first: how the phone's older services talk.
/// One conversation at a time.
public final class PlistChannel {
    public let stream: ByteStream
    /// Who we say we are.
    public let label: String

    public init(_ stream: ByteStream, label: String) {
        self.stream = stream
        self.label = label
    }

    /// As XML, which every service takes; `binary` for those that ask for it.
    public func send(_ message: [String: Any], binary: Bool = false) async throws {
        let body = try PropertyListSerialization.data(fromPropertyList: message, format: binary ? .binary : .xml, options: 0)
        var count = UInt32(body.count).bigEndian
        try await stream.write(Data(bytes: &count, count: 4) + body)
    }

    /// The next message. One that carries "Error" is thrown, with the phone's words for it.
    public func read() async throws -> [String: Any] {
        let count = try await stream.read(exactly: 4).reduce(0) { $0 << 8 | Int($1) }
        let body = try await stream.read(exactly: count)
        guard let message = try PropertyListSerialization.propertyList(from: body, format: nil) as? [String: Any] else { throw Failure("not a dictionary") }
        if let error = message["Error"] {
            let name = error as? String ?? message["ErrorString"] as? String ?? "\(error)"
            throw Failure((message["ErrorDescription"] as? String).map { "\(name) (\($0))" } ?? name)
        }
        return message
    }

    /// What a service reached through the list of services expects first.
    public func rsdCheckin() async throws {
        try await send(["Label": label, "ProtocolVersion": "2", "Request": "RSDCheckin"])
        for expected in ["RSDCheckin", "StartService"] {
            guard try await read()["Request"] as? String == expected else { throw Failure("check-in: no \(expected)") }
        }
    }
}
