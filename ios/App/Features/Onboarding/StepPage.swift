import SwiftUI

/// What went wrong, above everything.
struct Trouble {
    let text: String
    var title: LocalizedStringResource?
    /// The owner can go on once it is over.
    var isWait = false
    var icon = "exclamationmark.circle"
}

/// What only some people need: closed until they ask.
struct Question {
    let title: LocalizedStringResource, answer: String
    init(_ title: LocalizedStringResource, _ answer: LocalizedStringResource...) {
        (self.title, self.answer) = (title, answer.map { String(localized: $0) }.joined(separator: " "))
    }
}

/// A page of the setup: a drawing, a title and a line, a button. The drawing takes the room that is left, and is drawn smaller where
/// there is little.
struct StagePage<Art: View, Dock: View>: View {
    var trouble: Trouble?
    let title: LocalizedStringResource
    var text: LocalizedStringResource?
    /// What the page waits for.
    var waiting: LocalizedStringResource?
    var question: Question?
    @ViewBuilder let art: Art
    @ViewBuilder let dock: Dock
    @State private var isOpen = Demo.isAnswerOpen
    /// The closed page didn't fit.
    @State private var isTooLong = false

    var body: some View {
        ViewThatFits(in: .vertical) {
            whole(zoom: 1, bottom: 24)
            whole(zoom: 1)
            whole(zoom: 0.95)
            whole(zoom: 0.9)
            whole(zoom: 0.85)
            whole(zoom: 0.8)
            scrolling
        }
        .padding(.horizontal, Layout.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.page)
        .dock { dock }
    }

    private func whole(zoom: CGFloat, bottom: CGFloat = 0) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            note
            art.environment(\.zoom, zoom)
            words
            more
        }
        .padding(.bottom, bottom)
        .onAppear { if !isOpen { isTooLong = false } }
    }

    /// The title comes first, so that what lies below the button is the end of the drawing. A page that got too long only by its
    /// answer keeps its order.
    private var scrolling: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                note
                if isTooLong { words }
                art
                if !isTooLong { words }
                more
            }
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .defaultScrollAnchor(isTooLong ? .top : .bottom)
        .onAppear { if !isOpen { isTooLong = true } }
    }

    @ViewBuilder private var note: some View {
        if let trouble { Note(kind: trouble.isWait ? .wait : .fail, icon: trouble.icon, title: trouble.title, text: trouble.text) {} }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).type(.display).allowsTightening(true).foregroundStyle(.ink).accessibilityAddTraits(.isHeader)
            if let text { Text(text).type(.body).foregroundStyle(.ink2) }
        }
        .padding(.horizontal, 4).padding(.top, 4)
    }

    @ViewBuilder private var more: some View {
        if let waiting { WaitingLine(text: waiting).padding(.horizontal, 6).padding(.vertical, 4) }
        if let question {
            VStack(alignment: .leading, spacing: 0) {
                Button { withAnimation(Motion.change) { isOpen.toggle() } } label: {
                    HStack(spacing: 6) {
                        Text(question.title).type(.bodyMedium)
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).rotationEffect(.degrees(isOpen ? 90 : 0))
                    }
                    .frame(minHeight: 44).contentShape(.rect)
                }
                .buttonStyle(.plain)
                if isOpen { Text(verbatim: question.answer).type(.body).transition(.opacity) }
            }
            .foregroundStyle(.ink2)
            .padding(.horizontal, 4)
        }
    }
}

struct WaitingLine: View {
    let text: LocalizedStringResource

    var body: some View {
        HStack(spacing: 12) {
            Node(mark: .busy)
            Text(text).type(.body).foregroundStyle(.ink).frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// The buttons that stay at the bottom of a page.
    @ViewBuilder func dock(@ViewBuilder _ buttons: () -> some View) -> some View {
        let buttons = buttons()
        safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 4) { buttons }
                .padding(EdgeInsets(top: 28, leading: Layout.margin, bottom: 0, trailing: Layout.margin))
                .frame(maxWidth: .infinity)
                .background {
                    VStack(spacing: 0) {
                        LinearGradient(colors: [.page.opacity(0), .page], startPoint: .top, endPoint: .bottom).frame(height: 24)
                        Color.page
                    }
                    .ignoresSafeArea()
                }
        }
    }

    /// The bar of a step: back, the line of steps, and "Later" or a cross. `later`: what it does, if the owner may go on without this step.
    func stepBar(_ flow: SetupFlow, isDone: Bool = false, back: (() -> Void)? = nil, later: (() -> Void)? = nil) -> some View {
        navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let back {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(action: back) { Label { Text(.commonBack) } icon: { Image(systemName: "chevron.left") } }
                    }
                }
                ToolbarItem(placement: .principal) {
                    if let title = flow.title {
                        Text(title).type(.headline).foregroundStyle(.ink)
                    } else if let number = flow.step.number {
                        StepsBar(now: isDone ? Setup.numbers + 1 : number)
                    } else {
                        Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) // without anything in it the bar goes away
                    }
                }
                if flow.isGuide {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(action: flow.close) { Label { Text(.commonClose) } icon: { Image(systemName: "xmark") } }
                    }
                } else if let later {
                    ToolbarItem(placement: .topBarTrailing) { Button(action: later) { Text(.commonLater).type(.button) } }
                }
            }
    }
}

/// The numbered steps, as a small line.
private struct StepsBar: View {
    let now: Int

    var body: some View {
        HStack(spacing: 0) {
            ForEach(1...Setup.numbers, id: \.self) { step in
                if step > 1 { Rectangle().fill(step <= now ? .liveFill : .hairline).frame(width: 22, height: 2) }
                if step < now {
                    Circle().fill(.liveFill).frame(width: 8, height: 8)
                } else if step == now {
                    Circle().strokeBorder(.ink, lineWidth: 2.5).frame(width: 12, height: 12)
                } else {
                    Circle().strokeBorder(.outline, lineWidth: 1.5).frame(width: 8, height: 8)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(.commonStep(n: min(now, Setup.numbers), total: Setup.numbers)))
    }
}
