import SwiftUI
import UniformTypeIdentifiers

/// How to add this phone to one AI: the page gives the address, and the AI that has it is in.
struct AddPage: View {
    let model: AppModel
    /// As a step of the setup.
    var flow: SetupFlow?
    /// The AI is in.
    let done: () -> Void
    /// The owner has the address now.
    @State private var isGiven = Demo.isAway
    @State private var isCopied = false
    /// How many AIs had connected when the owner got the address.
    @State private var hellos: Int?

    var body: some View {
        let assistant = model.assistant
        Group {
            if assistant == .chatGPT {
                ShotsPage(title: assistant.addTitle, shots: Shot.chatGPT, choices: AnyView(choices)) { dock }
            } else {
                StagePage(title: assistant.addTitle, choices: AnyView(choices)) {
                    NumberedLines(lines: assistant.lines).padding(.horizontal, 4).modifier(StagePanel())
                } dock: { dock }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .modifier(Bar(flow: flow))
        // The setup goes on by itself.
        .onChange(of: model.status?.hellos) { _, now in
            guard flow != nil, isGiven, let now else { return }
            if let hellos, now > hellos { done() } else { hellos = now } // the first count, or a new tunnel that starts at 0
        }
        .task(id: isCopied) {
            guard isCopied, (try? await Task.sleep(for: .seconds(3))) != nil else { return }
            isCopied = false
        }
        .sensoryFeedback(.success, trigger: isCopied) { $1 }
    }

    // MARK: which AI

    private struct Bar: ViewModifier {
        let flow: SetupFlow?

        func body(content: Content) -> some View {
            if let flow {
                content.stepBar(flow, back: { flow.go(.start) }, later: flow.later)
            } else {
                content.toolbarVisibility(.hidden, for: .tabBar)
            }
        }
    }

    /// The menu of the title.
    private var choices: some View {
        ForEach(Assistant.allCases) { assistant in
            Toggle(isOn: Binding { assistant == model.assistant } set: { _ in
                model.choose(assistant)
                (isGiven, isCopied) = (false, false)
            }) {
                Text(verbatim: assistant.name)
                Text(verbatim: say(assistant.tag))
            }
        }
    }

    // MARK: the buttons

    @ViewBuilder private var dock: some View {
        let questions = [model.assistant.question, Question(.guideSecretTitle, .guideSecretBody)]
        if isGiven {
            // An AI may say nothing until it is used. Then only the owner knows.
            Button(action: done) { Text(.commonDone) }.buttonStyle(.primary)
                .help(questions, more: .init(text: .guideComputerIos, action: share))
            Button(action: copy) { label }.buttonStyle(.plainInk)
        } else {
            Button(action: copy) { label }.buttonStyle(.primary)
                .help(questions, more: .init(text: .guideComputerIos, action: share))
        }
    }

    private var label: some View {
        let assistant = model.assistant
        return CopyLabel(text: assistant.page != nil ? .guideOpenIos(ai: assistant.pageName) : isCopied ? .commonCopied : .homeAddressCopyIos)
    }

    private func give() { (isGiven, hellos) = (true, model.status?.hellos) }

    private func copy() {
        UIPasteboard.general.copySecret(model.secrets.address)
        isCopied = true
        give()
        if let page = model.assistant.pageToOpen { UIApplication.shared.open(page) }
    }

    /// With the page to open there.
    private func share() {
        ShareSheet.show([model.assistant.page?.absoluteString, model.secrets.address].compactMap(\.self).joined(separator: "\n"))
        give()
    }
}

extension UIPasteboard {
    /// Whoever has the address with the key can use the phone, so it doesn't stay in the clipboard.
    func copySecret(_ text: String) {
        setItems([[UTType.utf8PlainText.identifier: text]], options: [.expirationDate: Date.now + 600])
    }
}

/// `ShareLink` doesn't tell that it was tapped, and the page has to know.
@MainActor private enum ShareSheet {
    static func show(_ text: String) {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
        var top = scene?.keyWindow?.rootViewController
        while let next = top?.presentedViewController { top = next }
        top?.present(UIActivityViewController(activityItems: [text], applicationActivities: nil), animated: true)
    }
}
