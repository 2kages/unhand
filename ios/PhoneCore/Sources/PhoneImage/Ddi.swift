import Foundation
import PhoneBytes
import PhoneXPC

/// What the developer image needs of the phone.
public protocol ImagePhone: Services {
    /// Looks whether everything is there that reads and operates the phone, on a new connection if need be: one opened before
    /// the image was mounted doesn't show what it brought. Throws `Ddi.noImage` if it isn't.
    func check() async throws
}

/// Apple's developer image, which brings the services that read and operate the phone. iOS keeps it, also over a restart.
/// Apple signs it for each phone and each time: `request` is what to send to Apple, `install` takes the answer.
///
/// What the request to Apple says, and waiting for the services after the install, are adapted from Freefall,
/// mac/src/image.rs, Copyright (c) 2026 Senol Dogan, MIT (ios/licenses/Freefall-MIT.txt).
public enum Ddi {
    /// The services that read and operate the phone are not there.
    public static let noImage = "developer-image-missing"
    /// iOS lists the image, but its services are not there.
    public static let stuck = "restart-needed"

    /// What Apple needs to know. Nil: the phone has everything already. `folder`: `BuildManifest.plist` and the four files it names.
    public static func request(_ phone: some ImagePhone, folder: URL) async throws -> Data? {
        do {
            try await phone.check()
            return nil
        } catch let failure as Failure where failure.why == noImage {}
        let assets = try await step("files", 10) { try Cryptex1Assets.load(folder) }
        if try await step("image", 5, { try await CryptexdClient.connect(phone).copyInstalled() }).contains("com.apple.MobileAsset.DDI") {
            throw Failure(stuck)
        }
        let asked = try await client(phone)
        let chip = try await step("chip", 5) { try await asked.readPersonalizationIdentifiers() }
        let domain = try assets.nonceDomain()
        let again = try await client(phone)
        let nonce = try await step("nonce", 5) { try await again.cryptexNonce(domain) }
        return try body(assets.buildIdentity, chip: chip, nonce: nonce)
    }

    public static func install(_ phone: some ImagePhone, folder: URL, answer: Data) async throws {
        try await install(phone, folder: folder, answer: answer, pause: 0.5)
    }

    static func install(_ phone: some ImagePhone, folder: URL, answer: Data, pause: Double) async throws {
        let ticket = try ticket(answer)
        let assets = try await step("files", 10) { try Cryptex1Assets.load(folder) }
        let client = try await client(phone)
        try await step("install", 90) { try await client.install(assets, ticket: ticket) }
        // Its services come up a moment later.
        for _ in 0..<10 {
            try await Task.sleep(nanoseconds: UInt64(pause * 1_000_000_000))
            if (try? await phone.check()) != nil { return }
        }
        throw Failure(stuck)
    }

    /// The request as Apple's server reads it.
    static func body(_ identity: Dictionary, chip: XPCObject, nonce: Data, uuid: UUID = UUID()) throws -> Data {
        var request = TSSRequest(uuid: uuid)
        try request.addCryptex1Tags(identity, chip: chip, nonce: nonce)
        // The app sends it. The library would send it unencrypted, and it holds the number of the phone's chip.
        return try PropertyListSerialization.data(fromPropertyList: allowed(request.tags, identity), format: .xml, options: 0)
    }

    /// Of the tags only our own and those that the image's manifest names, which is what Apple is known to sign.
    static func allowed(_ tags: Dictionary, _ identity: Dictionary) throws -> Dictionary {
        guard let parts = identity["Manifest"] as? Dictionary else { throw Failure("manifest") }
        let own = ["@HostPlatformInfo", "@VersionInfo", "@UUID", "@Cryptex1,Ticket", "Cryptex1,Nonce", "Cryptex1,ProductionMode", "Cryptex1,UDID"]
        return tags.filter { own.contains($0.key) || identity[$0.key] != nil || parts[$0.key] != nil }
    }

    /// `STATUS=0&MESSAGE=SUCCESS&REQUEST_STRING=<plist>`, or another status and why.
    static func ticket(_ answer: Data) throws -> Data {
        let text = String(decoding: answer, as: UTF8.self)
        guard let mark = text.range(of: "&REQUEST_STRING=") else {
            throw Failure("Apple: " + String(String.UnicodeScalarView(text.unicodeScalars.prefix(120))))
        }
        let list = try? dictionary(Data(text[mark.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines).utf8))
        guard let ticket = (list?["Cryptex1,Ticket"] ?? list?["ApImg4Ticket"]) as? Data else { throw Failure("Apple: \(text[..<mark.lowerBound])") }
        return ticket
    }

    /// A connection to cryptexd, which closes it after one answer.
    private static func client(_ phone: some ImagePhone) async throws -> CryptexdClient {
        try await step("service", 5) { try await CryptexdClient.connect(phone) }
    }

    /// `within`, with what was being done in front of any failure.
    @discardableResult
    private static func step<T>(_ what: String, _ seconds: Double, _ work: @escaping @Sendable () async throws -> T) async throws -> T {
        try await within(what, seconds) {
            do { return try await work() } catch let failure as Failure where failure.why != noImage { throw Failure("\(what): \(failure.why)") }
        }
    }
}
