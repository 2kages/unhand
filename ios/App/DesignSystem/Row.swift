import SwiftUI

/// One row of a card. In a button it leads somewhere, and says so at its end.
struct Row<Extra: View>: View {
    enum End: String { case screen = "chevron.right", web = "arrow.up.right", remove = "minus.circle" }
    var icon: String?
    let title: String
    var isStrong = false, isSmall = false
    var detail: String?
    var value: String?
    var end: End?
    @ViewBuilder let extra: Extra

    var body: some View {
        HStack(alignment: isCentred ? .center : .top, spacing: 14) {
            if let icon { Image(systemName: icon).font(.system(size: 18, weight: .medium)).frame(width: 20, height: 23) }
            VStack(alignment: .leading, spacing: 0) {
                Text(title).type(isStrong ? .bodyMedium : isSmall ? .detail : .body)
                if let detail { Text(detail).type(.detail).foregroundStyle(.ink2) }
                extra
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let value { Text(value).type(.body).foregroundStyle(.ink3) }
            if let end { Image(systemName: end.rawValue).font(.system(size: 14, weight: .semibold)).foregroundStyle(.ink3).accessibilityHidden(true) }
        }
        .foregroundStyle(.ink)
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .frame(minHeight: 54)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    /// A row that leads somewhere has its icon in the middle, one that explains has it at the first line.
    private var isCentred: Bool { end != nil || (detail == nil && Extra.self == EmptyView.self) }
}

extension Row where Extra == EmptyView {
    init(_ icon: String? = nil, _ title: LocalizedStringResource, isStrong: Bool = false, isSmall: Bool = false, detail: LocalizedStringResource? = nil, value: String? = nil, end: End? = nil) {
        self.init(icon: icon, title: String(localized: title), isStrong: isStrong, isSmall: isSmall, detail: detail.map { String(localized: $0) }, value: value, end: end) {}
    }
}

/// For rows: the surface darkens while it is pressed.
struct RowButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(isEnabled ? 1 : 0.4)
            .background(configuration.isPressed ? Color.raised : .clear)
            .animation(Motion.tap, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == RowButtonStyle {
    static var row: Self { Self() }
}
