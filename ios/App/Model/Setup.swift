import Foundation

/// The steps before the app is ready, in their order. First the phone, then the AI: the test needs no AI, so what fails after it
/// is on the AI's side. The raw value is stored.
enum Setup: String, CaseIterable, Comparable {
    /// `local` asks for the local network, without which Settings doesn't show Developer Mode. `start` is the first start and the
    /// test. `connect` asks which AI, `add` shows how to add the address to it, `try` waits for its first command.
    case welcome, local, developer, pair, vpn, start, connect, add, `try`, done

    static func < (a: Setup, b: Setup) -> Bool { a.index < b.index }
    var next: Setup { self == .done ? .done : Self.allCases[index + 1] }
    private var index: Int { Self.allCases.firstIndex(of: self)! }

    /// Which of the five numbered steps this belongs to.
    var number: Int? {
        switch self {
        case .local, .developer: 1
        case .pair: 2
        case .vpn, .start: 3
        case .connect, .add: 4
        case .try: 5
        case .welcome, .done: nil
        }
    }
    static let numbers = 5

    /// Where to go on. What is true of the phone counts more than what was stored.
    /// `hasOffered`: this app has been in Settings once, so the question about the local network is answered.
    /// `isDeveloperModeOn`: nil if iOS doesn't say.
    static func resumed(from stored: String?, isPaired: Bool, hasOffered: Bool, isDeveloperModeOn: Bool?) -> Setup {
        let step: Setup? = switch stored {
        // The steps of older versions.
        case "about", "check": .local
        case "test": .start
        case "voice", "last": .done
        default: stored.flatMap(Setup.init)
        }
        // Paired by a version of this app that had no steps.
        guard let step else { return isPaired ? .done : .welcome }
        guard !isPaired, step > .welcome else { return step }
        if !hasOffered { return .local }
        // Stored is `pair` once the owner went to Settings to turn it on: the restart closes the app.
        return isDeveloperModeOn == true || (step >= .pair && isDeveloperModeOn == nil) ? .pair : .developer
    }
}
