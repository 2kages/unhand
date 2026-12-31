import SwiftUI

/// A capsule. `primary`: one on each screen. `small`: inside a card.
struct CapsuleButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, small, onNote, plain, bad }
    let kind: Kind
    /// In a card, where there is less room.
    var isLow = false
    var isBusy = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .type(isSmall ? .smallButton : .button)
            .lineLimit(1).minimumScaleFactor(0.8)
            .labelStyle(TightLabelStyle())
            .opacity(isBusy ? 0 : 1)
            .overlay { if isBusy { ProgressView().tint(text) } }
            .foregroundStyle(text)
            .padding(.horizontal, isSmall ? 16 : 22)
            .frame(maxWidth: isSmall ? nil : .infinity, minHeight: height)
            .background(fill, in: .capsule)
            .contentShape(.capsule)
            .compositingGroup() // fades as one
            .scaleEffect(configuration.isPressed && !isPlain ? 0.98 : 1)
            .opacity(!isEnabled && !isBusy ? 0.35 : configuration.isPressed ? (isPlain ? 0.6 : 0.88) : 1)
            .animation(Motion.tap, value: configuration.isPressed)
    }

    private var isSmall: Bool { kind == .small || kind == .onNote }
    private var isPlain: Bool { kind == .plain || kind == .bad }
    private var height: CGFloat { isSmall ? 40 : isPlain ? 44 : isLow ? 48 : 52 }
    private var text: Color { kind == .primary ? .onInk : kind == .bad ? .fail : .ink }
    private var fill: Color {
        switch kind {
        case .primary: .ink
        case .secondary, .small: .raised
        case .onNote: .surface
        case .plain, .bad: .clear
        }
    }
}

extension ButtonStyle where Self == CapsuleButtonStyle {
    static var primary: Self { Self(kind: .primary) }
    static func primary(isBusy: Bool) -> Self { Self(kind: .primary, isBusy: isBusy) }
    static var secondary: Self { Self(kind: .secondary) }
    static var small: Self { Self(kind: .small) }
    static var onNote: Self { Self(kind: .onNote) }
    static var plainInk: Self { Self(kind: .plain) }
    /// It takes something away.
    static var plainBad: Self { Self(kind: .bad) }
    static func inCard(isPrimary: Bool) -> Self { Self(kind: isPrimary ? .primary : .secondary, isLow: true) }
}

/// The button copies something before it does what it says.
struct CopyLabel: View {
    let text: LocalizedStringResource

    var body: some View { Label { Text(text) } icon: { Image(systemName: "doc.on.doc") } }
}

private struct TightLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.icon.font(.system(size: 15, weight: .medium))
            configuration.title
        }
    }
}
