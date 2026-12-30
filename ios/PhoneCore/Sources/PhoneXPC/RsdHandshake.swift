// Ported from idevice 0.1.69, src/services/rsd.rs, Copyright (c) 2026 Jackson Coxson, MIT (ios/licenses/idevice-MIT.txt).
import Foundation
import PhoneBytes

/// The list of the phone's services, which it gives on the first port of the tunnel ("remote service discovery").
public struct RsdHandshake: Sendable {
    /// `RsdService` in the Rust code, a name that a protocol has there too.
    public struct Service: Equatable, Sendable {
        public let entitlement: String
        public let port: UInt16
        public let usesRemoteXpc: Bool
        public let features: [String]?
        public let serviceVersion: Int64?
    }

    public let services: [String: Service]
    public let protocolVersion: Int64
    public let properties: [String: XPCObject]
    public let uuid: String

    /// Asks over `stream`, and closes it.
    public init(stream: ByteStream) async throws {
        try await self.init(stream: stream, uuid: RemoteXpcClient.defaultHandshakeUuid)
    }

    init(stream: ByteStream, uuid: UUID) async throws {
        defer { stream.close() }
        let client = try await RemoteXpcClient(stream)
        try await client.doHandshake()
        try await client.sendDeviceHandshake(uuid: uuid)
        let told = try await client.recvRoot()
        func missing(_ what: String) -> Failure { Failure("missing \(what) in RSD handshake") }
        guard let listed = told["Services"]?.asDictionary else { throw missing("Services dictionary") }
        guard let version = told["MessagingProtocolVersion"]?.asSignedInteger else { throw missing("MessagingProtocolVersion") }
        guard let phone = told["UUID"]?.asString else { throw missing("UUID") }
        guard let properties = told["Properties"]?.asDictionary else { throw missing("Properties dictionary") }
        // A service without an entitlement or a port is left out.
        services = Dictionary(uniqueKeysWithValues: listed.compactMap { name, service in
            guard let entitlement = service["Entitlement"]?.asString, let port = service["Port"]?.asString.flatMap(UInt16.init) else { return nil }
            let properties = service["Properties"]
            return (name, Service(
                entitlement: entitlement, port: port, usesRemoteXpc: properties?["UsesRemoteXPC"]?.asBoolean ?? false,
                features: properties?["Features"]?.asArray?.compactMap(\.asString), serviceVersion: properties?["ServiceVersion"]?.asSignedInteger))
        })
        protocolVersion = version
        self.uuid = phone
        self.properties = Dictionary(uniqueKeysWithValues: properties.map { ($0, $1) })
    }
}

/// The services of a list, reached through `dialer`.
public struct RsdServices: Services {
    public let rsd: RsdHandshake
    public let dialer: Dialer

    public init(_ rsd: RsdHandshake, through dialer: Dialer) {
        self.rsd = rsd
        self.dialer = dialer
    }

    public func open(_ service: String) async throws -> ByteStream {
        guard let port = rsd.services[service]?.port else { throw Failure("service not found: \(service)") }
        return try await dialer.connect(port: port)
    }
}

/// One who talks to a service of the phone that is on the list.
public protocol RsdService: Sendable {
    static var rsdServiceName: String { get }
    /// Does what the service expects first. Ends the connection when nobody holds the client any more.
    init(stream: ByteStream) async throws
}

extension Services {
    /// Opens the service that `Client` talks to.
    public func connect<Client: RsdService>(_: Client.Type = Client.self) async throws -> Client {
        let stream = try await open(Client.rsdServiceName)
        do { return try await Client(stream: stream) } catch {
            stream.close()
            throw error
        }
    }
}
