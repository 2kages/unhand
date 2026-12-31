import SwiftUI

/// Light or dark. It is chosen in the app, and light until then, whatever the phone is set to.
enum Look: String, CaseIterable, Identifiable {
    case light, dark, system

    var id: Self { self }
    var name: LocalizedStringResource {
        switch self {
        case .light: .lookLight
        case .dark: .lookDark
        case .system: .lookSystem
        }
    }
    var style: UIUserInterfaceStyle {
        switch self {
        case .light: .light
        case .dark: .dark
        case .system: .unspecified
        }
    }

    static let key = "look"
    static func stored(in defaults: UserDefaults) -> Self { defaults.string(forKey: key).flatMap(Self.init) ?? .light }
    @MainActor static var now: Self { Store.shared.now }
    @MainActor static func choose(_ look: Self) {
        Store.shared.now = look
        UserDefaults.standard.set(look.rawValue, forKey: key)
    }

    @MainActor @Observable fileprivate final class Store {
        static let shared = Store()
        var now = Look.stored(in: .standard)
    }

    /// In the background of a window: gives it the look, with all sheets and questions in it. (`preferredColorScheme` leaves a sheet
    /// that is open as it was when the choice goes back to the phone's.)
    struct Setter: UIViewRepresentable {
        let look: Look

        func makeUIView(context: Context) -> Probe { Probe() }
        func updateUIView(_ view: Probe, context: Context) { view.style = look.style }

        final class Probe: UIView {
            var style = UIUserInterfaceStyle.light { didSet { window?.overrideUserInterfaceStyle = style } }
            override func didMoveToWindow() { window?.overrideUserInterfaceStyle = style }
        }
    }
}
