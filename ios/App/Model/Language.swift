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
        UserDefaults.standard.set(true, forKey: settled)
        guard language != now else { return }
        Store.shared.now = language
        UserDefaults.standard.set([language.rawValue], forKey: "AppleLanguages")
    }

    /// Views that read it are drawn anew when it changes. What runs beside the screen only reads it.
    @Observable fileprivate final class Store: @unchecked Sendable {
        static let shared = Store()
        var now = Bundle.main.preferredLocalizations.first.flatMap(Language.init) ?? .en
        var isOpen = false
    }

    // MARK: the first one

    /// Set once the language was chosen, by the owner or for them.
    private static let settled = "languageSettled"

    /// It is being found out which language to begin with. No words are on the screen until then.
    static var isOpen: Bool { Store.shared.isOpen }

    /// Before the first words of a new app: Vietnamese for a phone that speaks it and is in Vietnam, English for everybody else. Only a phone
    /// that speaks Vietnamese has to ask where it is, and `settle` does that.
    static func begin(isNew: Bool) {
        let isChosen = Bundle.main.bundleIdentifier.flatMap(UserDefaults.standard.persistentDomain)?["AppleLanguages"] != nil
        guard !Demo.isOn, mayBegin(isNew: isNew, isSettled: UserDefaults.standard.bool(forKey: settled), isChosenHere: isChosen) else { return }
        if ofPhone == .vi { Store.shared.isOpen = true } else { choose(.en) }
    }

    /// Never for someone who has chosen, in the app or in Settings, or who had the app before.
    static func mayBegin(isNew: Bool, isSettled: Bool, isChosenHere: Bool) -> Bool { isNew && !isSettled && !isChosenHere }

    static func settle() async {
        guard isOpen else { return }
        let language = await first(country: country, region: Locale.current.region?.identifier, zone: TimeZone.current.identifier)
        choose(language)
        Store.shared.isOpen = false
    }

    /// For a phone that speaks Vietnamese. Without an answer in time its region and its clock say where it is.
    static func first(within limit: Duration = .seconds(1), country: @escaping @Sendable () async -> String?, region: String?, zone: String) async -> Self {
        let answer = await withTaskGroup(of: String?.self) { group in
            group.addTask { await country() }
            group.addTask {
                try? await Task.sleep(for: limit)
                return nil
            }
            defer { group.cancelAll() }
            return await group.next() ?? nil
        }
        if let answer { return answer == "VN" ? .vi : .en }
        return region == "VN" && ["Asia/Ho_Chi_Minh", "Asia/Saigon"].contains(zone) ? .vi : .en
    }

    /// The country that the address of this phone belongs to, as Cloudflare in front of our relay sees it. By itself iOS would send along the
    /// language, the version of the app and that of the system.
    @Sendable private static func country() async -> String? {
        let plain = URLSessionConfiguration.ephemeral
        plain.httpAdditionalHeaders = ["User-Agent": "Unhand", "Accept-Language": "en"]
        let session = URLSession(configuration: plain)
        defer { session.invalidateAndCancel() }
        guard let url = URL(string: "https://\(Shared.relayHost)/cdn-cgi/trace"), let (data, _) = try? await session.data(from: url) else { return nil }
        return country(in: String(decoding: data, as: UTF8.self))
    }

    /// A line of it is `loc=VN`. `XX`: it isn't known.
    static func country(in trace: String) -> String? {
        let found = trace.split(whereSeparator: \.isNewline).first { $0.hasPrefix("loc=") }?.dropFirst(4)
        return found.flatMap { $0.count == 2 && $0 != "XX" ? String($0) : nil }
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
