import SwiftUI

/// What the owner is about to see outside of this app, drawn with our own means before it comes. The text beside it says the same,
/// so VoiceOver leaves it out.
struct Drawing<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 8) { content }
            .foregroundStyle(.ink)
            .padding(10)
            .background(.raised, in: .rect(cornerRadius: Layout.inner))
            .accessibilityHidden(true)
    }
}

/// A row or a field with its name.
struct DrawnEntry<End: View>: View {
    let name: String
    @ViewBuilder let end: End

    var body: some View {
        HStack(spacing: 8) {
            Text(verbatim: name).type(.detail).layoutPriority(1)
            Spacer(minLength: 0)
            end.foregroundStyle(.ink2)
        }
        .padding(.horizontal, 12).padding(.vertical, 8).frame(minHeight: 40).background(.surface, in: .rect(cornerRadius: 12))
    }
}

extension DrawnEntry where End == Text {
    /// `value`: what to choose or to type there.
    init(_ name: String, value: String) { self.init(name: name) { Text(verbatim: value).font(TextStyle.detail.font) } }
}

extension DrawnEntry where End == Image? {
    init(_ name: String, symbol: String? = nil) {
        self.init(name: name) { symbol.map { Image(systemName: $0).symbolRenderingMode(.monochrome) } }
    }
}

/// A question of iOS, with the answer to choose filled.
struct DrawnQuestion: View {
    let question: LocalizedStringResource

    var body: some View {
        Drawing {
            VStack(alignment: .leading, spacing: 10) {
                Text(question).type(.detailMedium).frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 8) {
                    answer(.obAskDeny, .detail).foregroundStyle(.ink2).background(.raised, in: .capsule)
                    answer(.obAskAllow, .detailMedium).foregroundStyle(.onInk).background(.ink, in: .capsule)
                }
            }
            .padding(12).background(.surface, in: .rect(cornerRadius: 12))
        }
    }

    private func answer(_ text: LocalizedStringResource, _ style: TextStyle) -> some View { Text(text).type(style).frame(maxWidth: .infinity, minHeight: 32) }
}
