import CryptoKit
import Foundation

/// Apple's developer image (`core/src/ddi.rs`), which the phone keeps once it has it. Its files come from a public copy of
/// those in Xcode 27.3 and are used only if they are the same, byte for byte. Apple signs it for this phone.
///
/// Fetching it from a fixed commit of that copy is adapted from Mobile Dive, iOS/App/FlightAssets.swift, Copyright 2026
/// PallavAg, Apache-2.0 (licenses/Apache-2.0.txt). The copy is doronz88/DeveloperDiskImage (MIT).
enum DeveloperImage {
    private static let files = [
        "BuildManifest.plist": "82dfaea6380c3c4e4c9f2d367b0f8524d3ccf3669ad5ce7d4a4f84b9daed61cb",
        "Image.dmg": "e4b0de4bdf85edaacd01da60813e19aace08c727acb4ceb0e5309c7a3d2d8cea",
        "Image.dmg.cryptex_info": "d4cc2a0ac05e7df055e508a121188f046e0c811fb51df3196b47fa6d27631dfc",
        "Image.dmg.root_hash": "757685da3dbc0d572682359ae9fb6ddcc53bf46f9af178359d55a03c6d40f500",
        "Image.dmg.trustcache": "d679b8aba65c3b38a0effb50c6e64865bcf83501bf614e212bd1343731b540ba",
    ]
    private static let commit = "03e4af735b4aed4139404f1ca3ad708033abca5a", path = "PersonalizedImages/Xcode_iOS_DDI_Cryptex"
    private static let sources = [
        "https://raw.githubusercontent.com/doronz88/DeveloperDiskImage/\(commit)/\(path)/",
        "https://cdn.jsdelivr.net/gh/doronz88/DeveloperDiskImage@\(commit)/\(path)/",
    ]

    static func mount(pairing: Data) async throws {
        let folder = URL.cachesDirectory.appending(path: "developer-image")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (name, sum) in files { try await fetch(name, sum, into: folder) }

        let with = ["pairing": pairing.base64EncodedString(), "folder": folder.path]
        guard let wanted = try await Core.ask("image_request", with)["request"] as? String else { return } // it is there already
        var request = URLRequest(url: URL(string: "https://gs.apple.com/TSS/controller?action=2")!)
        request.httpMethod = "POST"
        request.httpBody = Data(base64Encoded: wanted)
        request.setValue("text/xml; charset=\"utf-8\"", forHTTPHeaderField: "Content-Type")
        request.setValue("InetURL/1.0", forHTTPHeaderField: "User-Agent")
        let (answer, _) = try await URLSession.shared.data(for: request)
        try await Core.ask("image_install", with.merging(["answer": answer.base64EncodedString()]) { $1 })
    }

    private static func fetch(_ name: String, _ sum: String, into folder: URL) async throws {
        let file = folder.appending(path: name)
        let isRight = { (data: Data) in SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() == sum }
        if let data = try? Data(contentsOf: file), isRight(data) { return }
        for source in sources {
            guard let (data, _) = try? await URLSession.shared.data(from: URL(string: source + name)!), isRight(data) else { continue }
            return try data.write(to: file, options: .atomic)
        }
        throw Core.Failure(why: "download")
    }
}
