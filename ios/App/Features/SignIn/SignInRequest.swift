import SwiftUI

/// An AI asks to sign in (`../docs/protocol.md`). Its page shows a number, and the owner taps the same one here: whoever does
/// has that page before them, and not a request that somebody else started with the same address.
struct SignInRequest: View {
    let asking: Status.Asking
    /// The number they tapped. Nil: no.
    let answer: (String?) async -> Void
    @State private var isAnswered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer(minLength: 0)
            Intro(title: .signinAskTitle(ai: asking.name), text: .signinAskBody)
            HStack(spacing: 10) {
                ForEach(asking.numbers, id: \.self) { number in
                    Button { tap(number) } label: { Text(verbatim: number) }.buttonStyle(NumberButtonStyle())
                }
            }
            Note(asking.sure ? .neutral : .wait, asking.sure ? "arrow.turn.down.right" : "exclamationmark.triangle", source)
            Spacer(minLength: 0)
            Text(.signinAskNotYou).type(.detail).foregroundStyle(.ink3).frame(maxWidth: .infinity)
            Button { tap(nil) } label: { Text(.signinAskDeny) }.buttonStyle(.secondary)
        }
        .disabled(isAnswered)
        .padding(.horizontal, Layout.margin).padding(.bottom, 12)
        .background(Color.page)
    }

    /// Where the access goes says who gets in, whatever name the AI gives itself.
    private var source: LocalizedStringResource {
        if asking.host == "localhost" { return .signinAskLocal(ai: asking.name) }
        return asking.sure ? .signinAskSure(host: asking.host) : .signinAskUnsure(host: asking.host, ai: asking.name)
    }

    private func tap(_ number: String?) {
        Task {
            isAnswered = true
            await answer(number)
            // Still here: the tunnel didn't hear it.
            isAnswered = false
        }
    }
}

private struct NumberButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .type(.display).monospacedDigit().foregroundStyle(.ink)
            .frame(maxWidth: .infinity, minHeight: 84)
            .background(.surface, in: .rect(cornerRadius: Layout.card))
            .overlay { RoundedRectangle(cornerRadius: Layout.card).strokeBorder(Color.hairline) }
            .contentShape(.rect(cornerRadius: Layout.card))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(Motion.tap, value: configuration.isPressed)
    }
}
