import SwiftUI

/// What belongs to the page below it, and leaves it in view: as high as what is in it.
struct SheetPage<Content: View>: View {
    var title: String?
    /// A few words below the title.
    var text: String?
    @ViewBuilder let content: Content
    @State private var height: CGFloat = 320

    var body: some View {
        Scroll {
            VStack(alignment: .leading, spacing: 14) {
                if let title {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(title).type(.title).foregroundStyle(.ink).accessibilityAddTraits(.isHeader)
                        if let text { Text(text).type(.detail).foregroundStyle(.ink2) }
                    }
                }
                content
            }
            .padding(EdgeInsets(top: 32, leading: Layout.margin, bottom: 12, trailing: Layout.margin))
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
        .presentationBackground(.surface)
    }
}

extension SheetPage {
    init(_ title: LocalizedStringResource, @ViewBuilder content: () -> Content) { self.init(title: say(title), content: content) }
}

/// One of a few, on a sheet: a tap chooses it and closes the sheet.
struct Choices<Choice: Hashable & Identifiable>: View {
    let all: [Choice]
    let now: Choice
    let name: (Choice) -> String
    let choose: (Choice) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Card(inset: 16) {
            ForEach(all) { choice in
                Button {
                    choose(choice)
                    dismiss()
                } label: { Row(title: name(choice), end: choice == now ? .chosen : nil) {} }
                    .accessibilityAddTraits(choice == now ? .isSelected : [])
            }
        }
        .buttonStyle(.row)
    }
}

/// The names of two things side by side.
struct Fact: View {
    let name: LocalizedStringResource, value: String

    init(_ name: LocalizedStringResource, _ value: String) { (self.name, self.value) = (name, value) }

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            Text(name).type(.body).foregroundStyle(.ink)
            Text(value).type(.body).foregroundStyle(.ink2).multilineTextAlignment(.trailing).frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 16).padding(.vertical, 13).frame(minHeight: 50)
        .accessibilityElement(children: .combine)
    }
}
