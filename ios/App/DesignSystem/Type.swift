import SwiftUI

/// The text styles of ../design (tokens.json, `type`). Their size is fixed: they don't follow the text size of the phone.
enum TextStyle {
    case display, title, headline, body, bodyMedium, button, smallButton, detail, detailMedium, label, code, stamp
    /// What the owner says to the AI, in a drawing.
    case request
    /// What to do in another app; `stepNow`: that of the picture.
    case step, stepNow

    @MainActor private var values: (font: String, size: CGFloat, line: CGFloat, tracking: CGFloat) {
        switch self {
        case .display: Layout.isSmall ? ("Geist-SemiBold", 28, 34, -0.84) : ("Geist-SemiBold", 32, 38, -0.96)
        case .title: ("Geist-SemiBold", 26, 32, -0.65)
        case .headline: ("Geist-SemiBold", 17, 23, -0.17)
        case .body: ("Geist-Regular", 16, 23, -0.08)
        case .bodyMedium: ("Geist-Medium", 16, 23, -0.08)
        case .button: ("Geist-Medium", 16, 20, -0.08)
        case .smallButton: ("Geist-Medium", 15, 20, -0.08)
        case .detail: ("Geist-Regular", 14, 20, 0)
        case .detailMedium: ("Geist-Medium", 14, 20, 0)
        case .label: ("Geist-Medium", 13, 18, 0)
        case .code: ("GeistMono-Regular", 14, 20, 0)
        case .stamp: ("GeistMono-Regular", 12, 16, 0)
        case .request: ("Geist-Medium", 20, 28, 0)
        case .step: ("Geist-Regular", Layout.isSmall ? 14 : 15, 24, 0)
        case .stepNow: ("Geist-SemiBold", Layout.isSmall ? 14 : 15, 24, 0)
        }
    }
    @MainActor func font(_ zoom: CGFloat) -> Font { .custom(values.font, fixedSize: values.size * zoom) }
    @MainActor var line: CGFloat { values.line }
    @MainActor var tracking: CGFloat { values.tracking }
}

extension View {
    /// `zoom`: in a drawing, see `EnvironmentValues.zoom`.
    func type(_ style: TextStyle, zoom: CGFloat = 1) -> some View {
        font(style.font(zoom)).tracking(style.tracking * zoom).lineHeight(.exact(points: style.line * zoom))
    }
}
