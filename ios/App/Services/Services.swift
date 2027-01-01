import Foundation
import UserNotifications

/// What the model needs from the phone. A demo (`App/Demo`) and the tests put others in their place.
@MainActor
struct Services {
    var secrets: Secrets
    var save: (Secrets) throws -> Void
    /// What this app remembers for itself.
    var defaults: UserDefaults
    /// Whether AIs may call in, for the tunnel to read.
    var isOpen: Bool
    var setOpen: (Bool) -> Void
    /// How long screenshots stay, for the tunnel to read as well.
    var keep: Keep
    var setKeep: (Keep) -> Void
    var tunnel: TunnelControl
    /// Pairs the phone with itself. It calls back when Settings shows this app.
    var pair: (@escaping () -> Void) async throws -> Data
    var cancelPairing: () -> Void
    var mountDeveloperImage: (_ pairing: Data) async throws -> Void
    /// Has the button of this name pressed by way of the address. The answer: why it failed.
    var press: (_ name: String, _ address: String) async -> String?
    var history: History
    /// Nil: this build has no shortcut for it.
    var reconnect: Reconnect?
    /// What the tunnel says while the app is hidden, see `Shared.notice`.
    var setNotice: ([String]?) -> Void
    var wifi: () -> AsyncStream<Bool>
    /// Whether this iOS can pair with itself.
    var canPair: Bool
    /// Nil: iOS doesn't say.
    var isDeveloperModeOn: () -> Bool?
    /// How long to wait for the relay before the owner may give it a push.
    var push: TimeInterval = 5
    /// How long the shortcut takes at most, until the app is back.
    var reconnectTime: TimeInterval = 20
    /// How long something that may pass by itself is tried again before the owner hears of it. One look of the core for the way in takes
    /// up to 20 seconds, and it begins the next one a second later: so there are at least two. Two starts of the VPN, 15 seconds each,
    /// and two tries to reach the relay, 15 seconds each, have room in it as well.
    var patience: TimeInterval = 25

    static var live: Services {
        var pairing: Pairing? // a new one each time: it remembers what went wrong
        var canPair = false
        if #available(iOS 27, *) { canPair = true }
        // Earlier builds kept it in days, for the app alone.
        let days = UserDefaults.standard.integer(forKey: "keepPictures")
        let keep = Shared.keep ?? (days > 0 ? Keep(hours: days * 24) : .day)
        Shared.keep = keep
        return Services(
            secrets: Secrets.load() ?? Secrets(),
            save: { try $0.save() },
            defaults: .standard,
            isOpen: Shared.isOpen,
            setOpen: { Shared.isOpen = $0 },
            keep: keep,
            setKeep: { Shared.keep = $0 },
            tunnel: Vpn(),
            pair: { onOffer in
                let new = Pairing()
                pairing = new
                return try await new.run(onOffer: onOffer)
            },
            cancelPairing: { pairing?.cancel() },
            mountDeveloperImage: DeveloperImage.mount,
            press: AddressCall.press,
            history: History(folder: Shared.history),
            reconnect: .live,
            setNotice: { words in
                Shared.notice = words
                if words != nil { UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in } }
            },
            wifi: Pairing.wifi,
            canPair: canPair,
            isDeveloperModeOn: { DeveloperMode.isOn }
        )
    }
}

/// Turns the tunnel on and off, and asks it things. See `Vpn`.
@MainActor
protocol TunnelControl: AnyObject {
    /// Whether the app has been on the screen since it started.
    var isShown: Bool { get set }
    var isOn: Bool { get }
    /// The owner has not agreed to the VPN yet.
    var isNew: Bool { get }
    func load() async
    func turnOn() async throws
    func turnOff() async throws
    /// `with`: what goes with it, see `Word`. Nil: it does not answer.
    func ask(_ what: String, with: String?) async -> Status?
}

extension TunnelControl {
    func ask(_ what: String) async -> Status? { await ask(what, with: nil) }
}
