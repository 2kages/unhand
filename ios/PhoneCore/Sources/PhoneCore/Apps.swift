// Opening apps by the name on their icon, and links.
//
// Which apps count, and the few fields asked for (`loadApps`), are adapted from Mobile Dive, iOS/Native/Names.rs,
// Copyright 2026 PallavAg, Apache-2.0 (ios/licenses/Apache-2.0.txt). Changed: the folder of the app is kept too.
import Foundation
import PhoneBytes
import PhoneServices
import PhoneXPC

private let safari = "com.apple.mobilesafari"

struct App: Sendable {
    let name: String
    let id: String
    /// The part of its path that no other app has.
    let folder: String

    init(name: String, id: String, folder: String) { (self.name, self.id, self.folder) = (name, id, folder) }

    /// From the phone's list. nil: not one the owner has an icon of.
    init?(_ told: [String: Any]) {
        let text = { (key: String) in (told[key] as? String).flatMap { $0.isEmpty ? nil : $0 } }
        guard (told["SBAppTags"] as? [Any])?.contains(where: { $0 as? String == "hidden" }) != true, told["IsAppClip"] as? Bool != true, ["System", "User"].contains(text("ApplicationType")),
              // …/Application/<number>/Name.app for most, /Applications/Name.app for those that belong to iOS.
              let path = text("Path")?.split(separator: "/", omittingEmptySubsequences: false), let own = path.last,
              let name = text("CFBundleDisplayName") ?? text("CFBundleName"), let id = text("CFBundleIdentifier") else { return nil }
        self.init(name: name, id: id, folder: String(path.dropLast().last.flatMap { $0.contains("-") ? $0 : nil } ?? own))
    }

    enum Choice {
        case one(App)
        /// None, or several to choose from.
        case names([String])
    }

    /// The one app meant by `name`.
    static func choose(_ apps: [App], _ name: String) -> Choice {
        let wanted = plain(name)
        if wanted.isEmpty { return .names([]) }
        for test in [{ $0.same(wanted) }, { $0.starts(wanted) }, { $0.has(wanted) }] as [(String) -> Bool] {
            let found = apps.filter { test(plain($0.name)) }
            if found.count == 1 { return .one(found[0]) }
            if !found.isEmpty { return .names(found.map(\.name)) }
        }
        return apps.first { $0.id.lowercased() == name.lowercased() }.map { .one($0) } ?? .names([])
    }

    /// Without case, accents and signs, so that "may anh" finds "Máy ảnh".
    static func plain(_ s: String) -> String {
        s.decomposedStringWithCanonicalMapping.unicodeScalars
            .filter { $0.properties.isAlphabetic || [.decimalNumber, .letterNumber, .otherNumber].contains($0.properties.generalCategory) }
            .map { $0.properties.lowercaseMapping }.joined().replacing("đ", with: "d")
    }

    /// The order to open an app, with a link for it if given.
    static func launch(_ id: String, _ url: String?) -> XPCObject {
        var options: PhoneXPC.XPCDictionary = [
            "arguments": [],
            "environmentVariables": [:],
            "standardIOUsesPseudoterminals": true,
            "startStopped": false,
            "terminateExisting": false,
            "user": ["active": true],
            "platformSpecificOptions": .data(Data(#"<plist version="1.0"><dict/></plist>"#.utf8)),
        ]
        if let url { options["payloadURL"] = ["relative": .string(url)] }
        // Which version of the app is meant, from the phone's register of apps. Without it the phone takes the present one, and
        // waits 10 s where the Home Screen knows the app by an older one. This names none.
        options["installationResult"] = [
            "applicationBundleId": .string(id),
            "installationURL": ["relative": "file:///"],
            "databaseUUID": .uuid(UUID(uuid: UUID_NULL)),
            "databaseSequenceNumber": .uint64(0),
            "_persistentIdentifier": .data(Data()),
        ]
        return ["applicationSpecifier": ["bundleIdentifier": ["_0": .string(id)]], "options": .dictionary(options), "standardIOIdentifiers": [:]]
    }
}

extension Phone {
    /// Only these few fields: with all of them the answer alone would use up the memory iOS gives the extension.
    func loadApps() async throws {
        let list = try await service(InstallationProxyClient.self)
        apps = try await step("apps", 8) {
            try await list.browse([
                "ApplicationType": "Any",
                "ReturnAttributes": ["CFBundleIdentifier", "CFBundleDisplayName", "CFBundleName", "ApplicationType", "SBAppTags", "IsAppClip", "Path"],
            ]).compactMap(App.init)
        }.sorted { $0.name.utf8.lexicographicallyPrecedes($1.name.utf8) }
    }

    var appNames: String { apps.map(\.name).joined(separator: ", ") }

    private func app(_ name: String) async throws -> App {
        if case .one(let app) = App.choose(apps, name) { return app }
        // A name that isn't known may belong to an app installed since the list was read.
        try await loadApps()
        switch App.choose(apps, name) {
        case .one(let app): return app
        case .names([]): throw Failure("There is no app named \"\(name)\". Apps on this iPhone: \(appNames)")
        case .names(let similar): throw Failure("Several apps match \"\(name)\": \(similar.joined(separator: ", ")). Call again with the exact name.")
        }
    }

    /// Ends an app. The answer: whether it was running.
    func close(_ name: String) async throws -> Bool {
        let app = try await app(name), folder = "/\(app.folder)/"
        if Bundle.main.executablePath?.has(folder) == true {
            throw Failure("Closing this app would end your control of the iPhone. If the user wants that, ask them to swipe it closed themselves.")
        }
        guard let process = try await processes().first(where: { $0.file.has(folder) && !$0.file.has(".appex/") }) else { return false }
        try await end(process.pid)
        return true
    }

    /// Brings an app to the front, with a link for it if given. A link alone goes to Safari.
    func open(app: String?, url: String?) async throws {
        let app = try await self.app(app ?? safari)
        let stream = try await step("apps", 4) { [self] in try await open(AppServiceClient.rsdServiceName) }
        let service = try await step("apps", 4) { try await CoreDeviceServiceClient(stream: stream) }
        let answer = try await step("open", 15) { try await service.invoke("com.apple.coredevice.feature.launchapplication", App.launch(app.id, url)) }
        let pid = answer["processToken"]?["processIdentifier"]?.asSignedInteger
        // The answer comes before the app is on the screen.
        let ax = try await reader()
        for _ in 0..<25 {
            if let front = try? await ax.frontmostAppWithin(.seconds(2)), Int64(front.pid) == pid { break }
            try await pause(200)
        }
    }
}
