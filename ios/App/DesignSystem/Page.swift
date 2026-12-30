import SwiftUI

/// What scrolls on a page, with the distances between its parts.
struct Page<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Layout.cardGap) { content }
                .padding(EdgeInsets(top: 0, leading: Layout.margin, bottom: 24, trailing: Layout.margin))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.page)
    }
}

extension View {
    /// The name of a page in the bar.
    func pageTitle(_ title: String, subtitle: String? = nil) -> some View {
        navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 0) {
                        Text(title).type(.headline).foregroundStyle(.ink).lineLimit(1)
                        if let subtitle { Text(subtitle).type(.label).foregroundStyle(.ink3) }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                }
            }
    }
    func pageTitle(_ title: LocalizedStringResource) -> some View { pageTitle(String(localized: title)) }
}

extension EnvironmentValues {
    /// Of the page, if it is one of the numbered steps.
    @Entry var stepNumber: Int?
}

/// The large words at the top of a page.
struct Intro: View {
    let title: LocalizedStringResource
    var text: LocalizedStringResource?
    var style = TextStyle.display
    @Environment(\.stepNumber) private var number

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // VoiceOver has it from the line of steps in the bar.
            if let number { Text(.commonStep(n: number, total: Setup.numbers)).type(.detail).foregroundStyle(.ink2).padding(.bottom, -4).accessibilityHidden(true) }
            Text(title).type(style).allowsTightening(true).foregroundStyle(.ink).accessibilityAddTraits(.isHeader)
            if let text { Text(text).type(.body).foregroundStyle(.ink2) }
        }
        .padding(.top, 8).padding(.bottom, 10)
    }
}
