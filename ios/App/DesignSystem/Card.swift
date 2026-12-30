import SwiftUI

/// Rows on a surface, with a line between them.
struct Card<Content: View>: View {
    /// Where the lines between the rows begin.
    var inset: CGFloat = 50
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            Group(subviews: content) { rows in
                ForEach(rows.indices, id: \.self) { index in
                    if index > 0 { Color.hairline.frame(height: 1).padding(.leading, inset) }
                    rows[index].frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .background(Color.surface)
        .clipShape(.rect(cornerRadius: Layout.card))
        .overlay { RoundedRectangle(cornerRadius: Layout.card).strokeBorder(Color.hairline) }
    }
}

/// The surface behind one row of a `List`, where the rows of a card are the list's own.
struct CardRowBackground: View {
    let isFirst: Bool, isLast: Bool

    var body: some View {
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: isFirst ? Layout.card : 0, bottomLeadingRadius: isLast ? Layout.card : 0,
            bottomTrailingRadius: isLast ? Layout.card : 0, topTrailingRadius: isFirst ? Layout.card : 0
        )
        ZStack(alignment: .top) {
            Color.surface
            // The edge between two rows lies outside of what is seen.
            shape.strokeBorder(Color.hairline).padding(.top, isFirst ? 0 : -2).padding(.bottom, isLast ? 0 : -2)
            if !isFirst { Color.hairline.frame(height: 1).padding(.leading, 16) }
        }
        .clipped()
    }
}

struct SectionTitle: View {
    let text: Text
    var color = Color.ink3

    init(_ text: LocalizedStringResource) { self.text = Text(text) }
    init(_ text: Text, color: Color = .ink3) { (self.text, self.color) = (text, color) }

    var body: some View {
        text.type(.label).foregroundStyle(color).padding(.horizontal, 16).padding(.top, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// What stands below a card.
struct Footer: View {
    let text: String
    init(_ text: LocalizedStringResource) { self.text = say(text) }
    init(verbatim text: String) { self.text = text }

    var body: some View {
        Text(text).type(.detail).foregroundStyle(.ink3).padding(.horizontal, 16).frame(maxWidth: .infinity, alignment: .leading)
    }
}
