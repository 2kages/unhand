import SwiftUI

/// What only some people ask, and the answer: a few words, or something to do.
struct Question {
    struct Link {
        let text: LocalizedStringResource
        let action: () -> Void
    }
    let title: LocalizedStringResource
    var answer: String?
    var link: Link?

    init(_ title: LocalizedStringResource, _ answer: LocalizedStringResource...) { (self.title, self.answer) = (title, answer.map { say($0) }.joined(separator: " ")) }
    init(_ title: LocalizedStringResource, link: Link) { (self.title, self.link) = (title, link) }
}

extension View {
    /// Puts a round "?" beside a main button. `more`: a button of the sheet, for what somebody came here to do.
    func help(_ questions: [Question], more: Question.Link? = nil) -> some View { modifier(Helped(questions: questions, more: more)) }
}

private struct Helped: ViewModifier {
    let questions: [Question]
    let more: Question.Link?
    @State private var isOpen = Demo.isAnswerOpen
    /// It may open another sheet, so it waits until this one is gone.
    @State private var chosen: (() -> Void)?

    func body(content: Content) -> some View {
        HStack(spacing: 10) {
            content
            Button { isOpen = true } label: {
                QuestionMark(size: 56)
            }
            .buttonStyle(.plain)
        }
        .sheet(isPresented: $isOpen) {
            chosen?()
            chosen = nil
        } content: {
            HelpSheet(questions: questions, more: more) {
                chosen = $0
                isOpen = false
            }
        }
    }
}

/// 56 beside a main button, 44 beside the title of a sheet.
struct QuestionMark: View {
    let size: CGFloat

    var body: some View {
        Image(systemName: "questionmark").font(.system(size: size / 3, weight: .semibold)).foregroundStyle(.ink)
            .frame(width: size, height: size).background(.raised, in: .circle).contentShape(.circle)
            .accessibilityLabel(Text(.commonHelp))
    }
}

/// The questions only; a tap opens one answer and closes the one before.
struct HelpSheet: View {
    let questions: [Question]
    var more: Question.Link?
    /// Does what a link says.
    var choose: (@escaping () -> Void) -> Void = { $0() }
    @State private var open: Int?

    var body: some View {
        SheetPage {
            VStack(spacing: 0) {
                ForEach(questions.indices, id: \.self) { index in
                    if index > 0 { Rectangle().fill(.hairline).frame(height: 1) }
                    row(index)
                }
            }
            if let more { Button { choose(more.action) } label: { Text(more.text) }.buttonStyle(.secondary) }
        }
    }

    @ViewBuilder private func row(_ index: Int) -> some View {
        let question = questions[index], isOpen = open == index
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(Motion.change) { open = isOpen ? nil : index } } label: {
                HStack(spacing: 6) {
                    Text(question.title).type(.bodyMedium).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(.ink2).rotationEffect(.degrees(isOpen ? 90 : 0))
                }
                .foregroundStyle(.ink).frame(minHeight: 54).contentShape(.rect)
            }
            .buttonStyle(.plain)
            if isOpen {
                VStack(alignment: .leading, spacing: 0) {
                    if let answer = question.answer { Text(verbatim: answer).type(.body).foregroundStyle(.ink2) }
                    if let link = question.link {
                        Button { choose(link.action) } label: { Text(link.text).type(.body).underline().foregroundStyle(.ink).frame(minHeight: 44).contentShape(.rect) }
                            .buttonStyle(.plain).padding(.vertical, -10)
                    }
                }
                .padding(.bottom, 14).transition(.opacity)
            }
        }
        .padding(.horizontal, 2)
    }
}
