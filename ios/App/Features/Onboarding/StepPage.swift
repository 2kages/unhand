import SwiftUI

/// What only some people need: closed until they ask. `links`: each a line of its own, and what a tap
/// on its end does.
struct Question {
    struct Link {
        var text: LocalizedStringResource?
        let end: LocalizedStringResource
        let action: () -> Void
    }
    let title: LocalizedStringResource, answer: String
    let links: [Link]
    init(_ title: LocalizedStringResource, _ answer: LocalizedStringResource..., links: [Link] = []) {
        (self.title, self.answer, self.links) = (title, answer.map { say($0) }.joined(separator: " "), links)
    }
}

/// A page of the setup: a picture, a title and a line, a button. The drawing takes the room that is left, and is drawn smaller where
/// there is little.
struct StagePage<Art: View, Dock: View>: View {
    let title: LocalizedStringResource
    var text: LocalizedStringResource?
    /// What the page waits for.
    var waiting: LocalizedStringResource?
    /// Why the last try failed.
    var problem: String?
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
        VStack(alignment: .leading, spacing: Layout.isSmall ? 12 : 16) {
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
        Scroll {
            VStack(alignment: .leading, spacing: Layout.isSmall ? 12 : 16) {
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

    private var words: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).type(.display).allowsTightening(true).foregroundStyle(.ink).accessibilityAddTraits(.isHeader)
            if let text { Text(text).type(.body).foregroundStyle(.ink2) }
        }
        .padding(.horizontal, 4).padding(.top, 4)
    }

    @ViewBuilder private var more: some View {
        if let problem { Note(problem: problem) }
        if let waiting { WaitingLine(text: waiting).padding(.horizontal, 6).padding(.vertical, 4) }
        if let question {
            Disclosure(title: question.title, shared: $isOpen) {
                Text(verbatim: question.answer)
                ForEach(question.links.indices, id: \.self) { index in
                    let link = question.links[index], end = Text(link.end).underline().foregroundStyle(.ink)
                    Button(action: link.action) { (link.text.map { Text("\(Text($0)) \(end)") } ?? end).multilineTextAlignment(.leading) }.buttonStyle(.plain)
                }
            }
        }
    }
}

/// Something is in the way: what it is, by its name, and what to do about it. The page of the step comes back once it is gone.
struct FaultPage<Dock: View>: View {
    let fault: Condition
    var waiting: LocalizedStringResource?
    @ViewBuilder let dock: Dock

    var body: some View {
        StagePage(title: fault.title, text: fault.detail.map { "\($0)" }, waiting: waiting) { BigMark(mark: fault.mark, symbol: fault.symbol) } dock: { dock }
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
                .padding(EdgeInsets(top: Layout.isSmall ? 20 : 28, leading: Layout.margin, bottom: Layout.isSmall ? 16 : 0, trailing: Layout.margin))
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
                    if !flow.isAlone, let number = flow.step.number {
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
