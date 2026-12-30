import SwiftUI

/// A short remark that belongs to what is above it.
struct Note<Extra: View>: View {
    enum Kind { case neutral, live, wait, fail }
    let kind: Kind
    let icon: String
    var title: LocalizedStringResource?
    let text: String
    @ViewBuilder let extra: Extra

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon).font(.system(size: 16, weight: .medium)).foregroundStyle(tint).frame(width: 18, height: 20).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                if let title { Text(title).type(.detailMedium) }
                Text(text).type(.detail)
                extra
            }
            .foregroundStyle(.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .background(fill, in: .rect(cornerRadius: Layout.inner))
    }

    private var tint: Color {
        switch kind {
        case .neutral: .ink2
        case .live: .live
        case .wait: .wait
        case .fail: .fail
        }
    }
    private var fill: Color {
        switch kind {
        case .neutral: .raised
        case .live: .liveSoft
        case .wait: .waitSoft
        case .fail: .failSoft
        }
    }
}

extension Note where Extra == EmptyView {
    init(_ kind: Kind = .neutral, _ icon: String, title: LocalizedStringResource? = nil, _ text: LocalizedStringResource) {
        self.init(kind: kind, icon: icon, title: title, text: String(localized: text)) {}
    }
    init(problem: String) { self.init(kind: .fail, icon: "exclamationmark.circle", text: problem) {} }
}
