import SwiftUI

/// What scrolls on a page, with the distances between its parts.
struct Page<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        Scroll {
            VStack(alignment: .leading, spacing: Layout.cardGap) { content }
                .padding(EdgeInsets(top: 0, leading: Layout.margin, bottom: 24, trailing: Layout.margin))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.page)
    }
}

/// What scrolls, and lets a part of it come into view.
struct Scroll<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollViewReader { view in ScrollView { content.environment(\.scroller, view) } }
    }
}

extension EnvironmentValues {
    @Entry var scroller: ScrollViewProxy?
}

/// The title of a first page, which has no bar. `trail`: one quiet button beside it.
struct LargeTitle<Trail: View>: View {
    let text: LocalizedStringResource
    @ViewBuilder let trail: Trail

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(text).type(.display).allowsTightening(true).foregroundStyle(.ink)
                .contentTransition(.opacity).animation(Motion.change, value: text.key)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            trail
        }
        .padding(.horizontal, 4).padding(.top, 14).padding(.bottom, 8)
        .frame(minHeight: 60, alignment: .top)
    }
}

extension LargeTitle where Trail == EmptyView {
    init(_ text: LocalizedStringResource) { self.init(text: text) {} }
}

extension View {
    /// For the first page of a tab: no bar. What scrolls ends below the clock.
    func withoutBar() -> some View {
        toolbarVisibility(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) { Color.page.frame(height: 0).background(Color.page.ignoresSafeArea(edges: .top)) }
    }

    /// The name of a page in the bar.
    func pageTitle(_ title: String) -> some View {
        navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title).type(.headline).foregroundStyle(.ink).lineLimit(1).accessibilityAddTraits(.isHeader)
                }
            }
    }
    func pageTitle(_ title: LocalizedStringResource) -> some View { pageTitle(say(title)) }
}

/// The large words at the top of a page.
struct Intro: View {
    let title: String
    var text: String?
    var style = TextStyle.title

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).type(style).allowsTightening(true).foregroundStyle(.ink).accessibilityAddTraits(.isHeader)
            if let text { Text(text).type(.body).foregroundStyle(.ink2) }
        }
        .fixedSize(horizontal: false, vertical: true) // rather scrolls than loses words
        .padding(.horizontal, 4).padding(.top, 2).padding(.bottom, 6)
    }
}

/// What only some people need: closed until they ask.
struct Disclosure<Content: View>: View {
    let title: LocalizedStringResource
    /// For a page that has to know.
    var shared: Binding<Bool>?
    @ViewBuilder let content: Content
    @State private var own = false
    @Environment(\.scroller) private var scroller

    var body: some View {
        let open = shared ?? $own, isOpen = open.wrappedValue
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(Motion.change) { open.wrappedValue.toggle() } } label: {
                HStack(spacing: 6) {
                    Text(title).type(.bodyMedium)
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).rotationEffect(.degrees(isOpen ? 90 : 0))
                }
                .frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(.plain)
            if isOpen { VStack(alignment: .leading, spacing: 8) { content }.type(.body).padding(.bottom, 6).transition(.opacity) }
        }
        .foregroundStyle(.ink2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
        .id(title.key)
        .onChange(of: isOpen) {
            guard isOpen else { return }
            Task { withAnimation(Motion.change) { scroller?.scrollTo(title.key) } } // once it has its height
        }
    }
}
