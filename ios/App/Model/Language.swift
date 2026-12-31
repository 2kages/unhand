import SwiftUI

/// The language of the app. It is chosen in the app and changes at once. The choice is stored where iOS itself keeps the language
/// of an app, so its page in Settings says the same.
enum Language: String, CaseIterable, Identifiable {
    case en, vi

    var id: Self { self }
    /// Each in its own words.
    var name: String {
        switch self {
        case .en: "English"
        case .vi: "Tiếng Việt"
        }
    }

    /// With the region of the phone, which has its own way to write times.
    var locale: Locale {
        var parts = Locale.Components(locale: .current)
        parts.languageComponents = .init(languageCode: .init(rawValue))
        return Locale(components: parts)
    }

    static var now: Self { Store.shared.now }

    static func choose(_ language: Self) {
        guard language != now else { return }
        Store.shared.now = language
        UserDefaults.standard.set([language.rawValue], forKey: "AppleLanguages")
    }

    /// Views that read it are drawn anew when it changes. What runs beside the screen only reads it.
    @Observable fileprivate final class Store: @unchecked Sendable {
        static let shared = Store()
        var now = Bundle.main.preferredLocalizations.first.flatMap(Language.init) ?? .en
    }

    /// Of the phone, and so of Settings, which may be another one. Nil: none that this app speaks, or not known.
    static let ofPhone: Self? = {
        let defaults = UserDefaults.standard, key = "AppleLanguages"
        // The pictures of the demo choose both with an argument.
        let argument = Demo.isOn ? defaults.volatileDomain(forName: UserDefaults.argumentDomain)[key] : nil
        // What holds for every app. `persistentDomain` keeps the global one to itself.
        let phone = (argument ?? CFPreferencesCopyAppValue(key as CFString, kCFPreferencesAnyApplication)) as? [String]
        let hasOwn = Bundle.main.bundleIdentifier.flatMap(defaults.persistentDomain)?[key] != nil
        return ofPhone(global: phone, isChosenHere: hasOwn, preferred: Locale.preferredLanguages)
    }()

    /// `preferred` begins with the choice made for this app, so it speaks for the phone only without one.
    static func ofPhone(global: [String]?, isChosenHere: Bool, preferred: [String]) -> Self? {
        (global ?? (isChosenHere ? nil : preferred))?.first
            .flatMap { Locale(identifier: $0).language.languageCode?.identifier }.flatMap(Self.init)
    }
}

/// The words of a string in the language of the app. `Text` finds them by itself, from the environment.
func say(_ text: LocalizedStringResource) -> String {
    String(localized: text.inLanguage)
}

extension LocalizedStringResource {
    var inLanguage: Self {
        var text = self
        text.locale = Language.now.locale
        return text
    }
}

extension Date {
    func said(date: FormatStyle.DateStyle, time: FormatStyle.TimeStyle) -> String {
        formatted(FormatStyle(date: date, time: time, locale: Language.now.locale))
    }

    /// "5 minutes ago"
    var ago: String {
        guard timeIntervalSinceNow < -60 else { return say(.homeLastNow) }
        // It stands in the middle of a line, and Vietnamese gives it a capital.
        return formatted(RelativeFormatStyle(presentation: .named, locale: Language.now.locale)).lowercased()
    }
}
