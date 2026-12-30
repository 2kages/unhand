import Foundation

/// The steps before the app is ready, in their order. First the phone, then the AI: the test needs no AI, so what fails after it
/// is on the AI's side. `last` says that all is ready, `done` is behind it.
enum Setup: String, CaseIterable, Comparable {
    /// `connect` asks which AI, `add` shows how to add the address to it, `try` waits for its first command.
    case welcome, about, check, pair, vpn, start, test, connect, add, `try`, voice, last, done

    static func < (a: Setup, b: Setup) -> Bool { a.index < b.index }
    private var index: Int { Self.allCases.firstIndex(of: self)! }

    func next(with assistant: Assistant) -> Setup {
        // It is about ChatGPT Voice only.
        if self == .try, assistant != .chatGPT { return .last }
        return self == .done ? .done : Self.allCases[index + 1]
    }

    /// Which of the five numbered steps this belongs to.
    var number: Int? {
        switch self {
        case .check: 1
        case .pair: 2
        case .vpn, .start, .test: 3
        case .connect, .add: 4
        case .try: 5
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
