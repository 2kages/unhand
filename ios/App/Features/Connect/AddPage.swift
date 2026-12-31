import SwiftUI
import UniformTypeIdentifiers

/// How to add this phone to one AI. The page gives the address where that AI signs in, and waits: from then on the phone lets it
/// in by itself (`AppModel.expect`).
struct AddPage: View {
    let model: AppModel
    /// As a step of the setup.
    var flow: SetupFlow?
    /// The AI is in.
    let done: () -> Void
    /// The owner has the address now, and which one.
    @State private var given: Given? = Demo.isAway ? .signIn : nil
    @State private var isCopied = false
    @State private var isKeyOpen = Demo.isKeyOpen
    /// How many AIs had connected when the owner got the address with the key.
    @State private var hellos: Int?

    private enum Given { case signIn, key }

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
        .sheet(isPresented: $isKeyOpen) { KeyAddressSheet(model: model) { (given, hellos) = (.key, model.status?.hellos) } }
        .onChange(of: model.connections) { done() }
        .onChange(of: model.status?.hellos) { _, now in
            guard flow != nil, given == .key, let now else { return }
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
                (given, isCopied) = (nil, false)
            }) {
                Text(verbatim: assistant.name)
                Text(verbatim: say(assistant.tag))
            }
        }
    }

    // MARK: the buttons

    @ViewBuilder private var dock: some View {
        let assistant = model.assistant
        let questions = [assistant.question, Question(.guideNotIn, link: .init(text: .guideUseKey) { isKeyOpen = true })]
        // The way that the main button doesn't take.
        let more = assistant.isAddedOnComputer ? Question.Link(text: .homeAddressCopyIos) { copy {} } : Question.Link(text: .guideComputerIos, action: share)
        if given == .key {
            // The phone isn't asked then, so only the owner knows.
            Button(action: done) { Text(.commonDone) }.buttonStyle(.primary)
        } else if given == nil {
            Button(action: first) { label }.buttonStyle(.primary).help(questions, more: more)
        } else {
            Button(action: first) { label }.buttonStyle(.secondary).help(questions, more: more)
        }
    }

    @ViewBuilder private var label: some View {
        let assistant = model.assistant
        if assistant.isAddedOnComputer {
            Label { Text(.homeAddressShareIos) } icon: { Image(systemName: "square.and.arrow.up") }
        } else {
            CopyLabel(text: assistant.page != nil ? .guideOpenIos(ai: assistant.pageName) : isCopied ? .commonCopied : .homeAddressCopyIos)
        }
    }

    private func first() {
        if model.assistant.isAddedOnComputer { return share() }
        copy { if let page = model.assistant.pageToOpen { UIApplication.shared.open(page) } }
    }

    /// No secret: whoever has it still has to ask here, unless the owner is just adding an AI.
    private var address: String { model.secrets.signInAddress }

    /// `next`: what leads out of this app. The phone has to know before that an AI will come.
    private func copy(next: @escaping () -> Void) {
        UIPasteboard.general.string = address
        (isCopied, given) = (true, .signIn)
        Task {
            await model.expect()
            next()
        }
    }

    /// With the page to open there.
    private func share() {
        given = .signIn
        Task {
            await model.expect()
            ShareSheet.show([model.assistant.page?.absoluteString, address].compactMap(\.self).joined(separator: "\n"))
        }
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
