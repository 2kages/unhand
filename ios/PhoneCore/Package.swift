// swift-tools-version: 6.0
// The part of Unhand for iOS that talks to the phone and to the relay. One target per layer, lowest first; each is built and
// tested on a Mac without a phone: swift test --filter <Target>Tests
import Foundation
import PackageDescription

/// Layers and what they stand on. `PhoneBytes` is under all of them.
let layers: [(name: String, on: [String])] = [
    ("PhoneBytes", []),
    ("PhonePairing", []), // pairing with the phone, and the tunnel into it that carries IP packets
    ("PhoneTcp", []), // TCP over that tunnel, without the system's network
    ("PhoneXPC", []), // the list of the phone's services, and Apple's XPC over HTTP/2
    ("PhoneServices", ["PhoneXPC"]), // apps, touch and keys, pictures of the screen
    ("PhoneAX", []), // the screen reader, over DTX
    ("PhoneImage", ["PhoneXPC"]), // Apple's developer image, which the phone takes over XPC
    ("PhoneCore", ["PhonePairing", "PhoneTcp", "PhoneXPC", "PhoneServices", "PhoneAX", "PhoneImage"]), // tools, relay, history
]
/// PHONE_ONLY=PhoneXPC,PhoneServices leaves the other layers out, for as long as one of them does not compile.
let only = Context.environment["PHONE_ONLY"]?.split(separator: ",").map(String.init)
let made = layers.map(\.name).filter { name in
    FileManager.default.fileExists(atPath: "\(Context.packageDirectory)/Sources/\(name)") && (name == "PhoneBytes" || only?.contains(name) != false)
}

let package = Package(
    name: "PhoneCore",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "PhoneCore", targets: [made.contains("PhoneCore") ? "PhoneCore" : "PhoneBytes"])],
    targets: layers.filter { made.contains($0.name) }.flatMap { name, on -> [Target] in
        let under = (name == "PhoneBytes" ? [] : ["PhoneBytes"]) + on.filter(made.contains)
        let tests = FileManager.default.fileExists(atPath: "\(Context.packageDirectory)/Tests/\(name)Tests")
        return [.target(name: name, dependencies: under.map { .target(name: $0) })]
            + (tests ? [.testTarget(name: "\(name)Tests", dependencies: [.target(name: name)], resources: [.copy("Vectors")].filter { _ in
                FileManager.default.fileExists(atPath: "\(Context.packageDirectory)/Tests/\(name)Tests/Vectors") })] : [])
    },
    swiftLanguageModes: [.v5]
)
// The Mac test tool: the same core as the app, with a phone on this Mac's Wi-Fi.
if made.contains("PhoneCore"), FileManager.default.fileExists(atPath: "\(Context.packageDirectory)/Sources/phonectl") {
    package.targets.append(.executableTarget(name: "phonectl", dependencies: ["PhoneCore"]))
}
