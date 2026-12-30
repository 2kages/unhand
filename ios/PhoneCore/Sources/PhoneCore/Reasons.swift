import os


/// Why the phone can't be operated, for the app to tell apart: only its owner can do something about these.
enum Reason {
    static let notPaired = "pairing-rejected"
    static let noService = "pairing-service-not-found"
    /// iOS lets nobody in who comes over mobile data, but leaves alone who came in before.
    static let onMobile = "mobile-data"
    static let noTunnel = "tunnel-off"
    /// The services that read and operate the phone come with Apple's developer image.
    static let noImage = "developer-image-missing"

    static let all = [notPaired, noService, onMobile, noTunnel, noImage]
}

/// For whoever reads the phone's log: what went wrong without stopping anything.
func complain(_ what: String) { Logger(subsystem: "Unhand", category: "core").error("\(what, privacy: .public)") }
