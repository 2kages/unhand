import SwiftUI

/// ../design/tokens.json, `motion`.
enum Motion {
    static let tap = Animation.timingCurve(0.2, 0, 0, 1, duration: 0.12)
    static let change = Animation.timingCurve(0.2, 0, 0, 1, duration: 0.22)
    static let line = Animation.timingCurve(0.3, 0, 0, 1, duration: 0.42)
    static let touch = Animation.timingCurve(0, 0, 0.2, 1, duration: 0.7)
    /// In place of `line` and `touch` with Reduce Motion.
    static let fade = Animation.linear(duration: 0.15)
}

enum Layout {
    static let margin: CGFloat = 20, cardPadding: CGFloat = 16, cardGap: CGFloat = 12, rail: CGFloat = 24, railGap: CGFloat = 14
    /// The corners that the system gives the cards of a list.
    static let card: CGFloat = 26
    static let inner: CGFloat = 14
    /// The iPhone SE, and larger ones with Display Zoom.
    @MainActor static let isSmall = UIScreen.main.bounds.height < 700
}
