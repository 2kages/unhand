import Foundation

/// The steps before the app is ready, in their order. `last` says that all is ready, `done` is behind it.
enum Setup: String, CaseIterable, Comparable {
    case welcome, about, check, pair, vpn, start, connect, test, voice, last, done

    static func < (a: Setup, b: Setup) -> Bool { a.index < b.index }
    var next: Setup { self == .done ? .done : Self.allCases[index + 1] }
    private var index: Int { Self.allCases.firstIndex(of: self)! }

    /// Which of the five numbered steps this belongs to.
    var number: Int? {
        switch self {
        case .check: 1
        case .pair: 2
        case .vpn, .start: 3
        case .connect: 4
        case .test: 5
        case .welcome, .about, .voice, .last, .done: nil
        }
    }
    static let numbers = 5

    /// Where to go on. What is true of the phone counts more than what was stored.
    static func resumed(from stored: String?, isPaired: Bool) -> Setup {
        // Paired by a version of this app that had no steps.
        guard let step = stored.flatMap(Setup.init) else { return isPaired ? .done : .welcome }
        return isPaired ? step : min(step, .pair)
    }
}
