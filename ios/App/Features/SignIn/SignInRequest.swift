import SwiftUI

/// An AI asks to sign in (`../docs/protocol.md`). Its page shows a number, and the owner taps the same one here: whoever does
/// has that page before them, and not a request that somebody else started with the same address. Then: how it ended.
struct SignInRequest: View {
    let model: AppModel
    /// What was shown last, while the page goes away.
    @State private var last: SignIn?
    @State private var isAnswered = false

    var body: some View {
        ZStack {
            Color.page.ignoresSafeArea()
            if let signIn = model.signIn ?? last {
                let ai = signIn.asking.name
                switch signIn.stage {
                case .asking, .waiting: question(signIn)
                case .connected: end(isGood: true, .addDone(ai: ai), .addDoneBody, model.isSettingUp ? .commonContinue : .commonDone)
                case .wrong: end(isGood: false, .askWrong, .askWrongBody(ai: ai), .askOk)
                case .late: end(isGood: false, .askLate, .askLateBody(ai: ai), .askOk)
                }
            }
        }
        .animation(Motion.change, value: model.signIn?.stage)
        .onChange(of: model.signIn, initial: true) { if let signIn = model.signIn { last = signIn } }
        .sensoryFeedback(trigger: model.signIn?.stage) { _, now in
            switch now {
            case .asking: .warning
            case .connected: .success
            case .wrong, .late: .error
            default: nil
            }
        }
    }

    private func question(_ signIn: SignIn) -> some View {
        let asking = signIn.asking, isWaiting = signIn.stage != .asking
        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Intro(title: say(.signinAskTitle(ai: asking.name)), text: say(.signinAskBody), style: .display)
                HStack(spacing: 10) {
                    ForEach(asking.numbers, id: \.self) { number in
                        Button { tap(number) } label: { Text(verbatim: number) }.buttonStyle(NumberButtonStyle())
                    }
                }
                .opacity(isWaiting ? 0.35 : 1)
                Note(asking.sure ? .neutral : .wait, asking.sure ? "info.circle" : "exclamationmark.circle", source(asking))
            }
            .padding(.horizontal, Layout.margin)
            .containerRelativeFrame(.vertical, alignment: .center) { height, _ in height }
        }
        .scrollBounceBehavior(.basedOnSize)
        .disabled(isAnswered || isWaiting)
        .dock {
            if isWaiting {
                WaitingLine(text: .obTryWaiting(ai: asking.name)).frame(minHeight: 82)
            } else {
                Text(.signinAskNotYou).type(.detail).foregroundStyle(.ink3).multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.bottom, 8)
                Button { tap(nil) } label: { Text(.signinAskDeny) }.buttonStyle(.secondary).disabled(isAnswered)
            }
        }
    }

    private func end(isGood: Bool, _ title: LocalizedStringResource, _ text: LocalizedStringResource, _ button: LocalizedStringResource) -> some View {
        StagePage(title: title, text: text) { BigMark(isGood: isGood) } dock: {
            Button { model.closeSignIn() } label: { Text(button) }.buttonStyle(.primary)
        }
    }

    /// Where the access goes says who gets in, whatever name the AI gives itself.
    private func source(_ asking: Status.Asking) -> LocalizedStringResource {
        if asking.host == "localhost" { return .signinAskLocal(ai: asking.name) }
        return asking.sure ? .signinAskSure(host: asking.host) : .signinAskUnsure(host: asking.host, ai: asking.name)
    }

    private func tap(_ number: String?) {
        Task {
            isAnswered = true
            await model.answer(number)
            // Still here: the tunnel didn't hear it.
            isAnswered = false
        }
    }
}

private struct NumberButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .type(.display).monospacedDigit().foregroundStyle(.ink)
            .frame(maxWidth: .infinity, minHeight: 96)
            .background(.surface, in: .rect(cornerRadius: Layout.card))
            .overlay { RoundedRectangle(cornerRadius: Layout.card).strokeBorder(Color.hairline) }
            .contentShape(.rect(cornerRadius: Layout.card))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(Motion.tap, value: configuration.isPressed)
    }
}

/// The question lies over everything, whatever the owner is doing: the AI's page waits for two minutes. It has a window of its own,
/// as a view can't cover a sheet that another one has opened.
@MainActor enum SignInWindow {
    private static var window: UIWindow?

    static func show(_ isShown: Bool, _ model: AppModel) {
        guard isShown != (window != nil) else { return }
        if isShown {
            guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
            let new = UIWindow(windowScene: scene)
            new.windowLevel = .normal + 1
            new.rootViewController = UIHostingController(rootView: Styled { SignInRequest(model: model) })
            new.alpha = 0
            new.makeKeyAndVisible()
            window = new
            UIView.animate(withDuration: 0.22) { new.alpha = 1 }
        } else if let old = window {
            window = nil
            UIView.animate(withDuration: 0.22) { old.alpha = 0 } completion: { _ in old.isHidden = true }
        }
    }
}
