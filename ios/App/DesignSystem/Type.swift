import SwiftUI

/// The text styles of ../design (tokens.json, `type`). Their size is fixed: they don't follow the text size of the phone.
enum TextStyle {
    case display, title, headline, body, bodyMedium, button, smallButton, detail, detailMedium, label, code, stamp

    private var values: (font: String, size: CGFloat, line: CGFloat, tracking: CGFloat) {
        switch self {
        case .display: ("Geist-SemiBold", 32, 38, -0.96)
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
        }
    }
    var font: Font { .custom(values.font, fixedSize: values.size) }
    var line: CGFloat { values.line }
    var tracking: CGFloat { values.tracking }
}

extension View {
    func type(_ style: TextStyle) -> some View {
        font(style.font).tracking(style.tracking).lineHeight(.exact(points: style.line))
    }
}
