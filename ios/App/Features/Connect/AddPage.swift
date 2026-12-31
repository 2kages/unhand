import SwiftUI
import UniformTypeIdentifiers

/// How to add this phone to one AI. The page gives the address where that AI signs in, and waits: the AI asks to get in, and the
/// owner answers on this phone (`SignInRequest`).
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
        StagePage(title: assistant.addTitle, text: assistant == .other ? .guideAsksOther : .guideAsks(ai: assistant.name),
                  waiting: given == nil ? nil : assistant.waiting,
                  question: .init(assistant == .chatGPT ? .guideHelp : .guideMore, assistant.note, links: links)) {
            art
        } dock: {
            switch given {
            case nil:
                Button(action: first) { Text(title) }.buttonStyle(.primary)
                if isCommand { Button(action: copy) { Text(isCopied ? .commonCopied : .guideCommandCopy) }.buttonStyle(.plainInk) }
            case .signIn: Button(action: first) { Text(title) }.buttonStyle(.secondary)
            // With the key the phone isn't asked, so only the owner knows.
            case .key: Button(action: done) { Text(.obConnectAdded) }.buttonStyle(.primary)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .modifier(Bar(flow: flow, picker: picker))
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

    /// In the setup the bar has the line of steps, so it stands below.
    private struct Bar<Picker: View>: ViewModifier {
        let flow: SetupFlow?
        let picker: Picker

        func body(content: Content) -> some View {
            if let flow {
                content
                    .safeAreaInset(edge: .top, spacing: 0) { picker.padding(.bottom, 8).frame(maxWidth: .infinity).background(Color.page) }
                    .stepBar(flow, back: { flow.go(.start) }, later: flow.later)
            } else {
                content
                    .toolbar { ToolbarItem(placement: .principal) { picker } }
                    .toolbarVisibility(.hidden, for: .tabBar)
            }
        }
    }

    private var picker: some View {
        Menu {
            ForEach(Assistant.allCases) { assistant in
                Toggle(isOn: Binding { assistant == model.assistant } set: { _ in
                    model.choose(assistant)
                    (given, isCopied) = (nil, false)
                }) {
                    Text(verbatim: assistant.name)
                    Text(verbatim: say(assistant.tag))
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(verbatim: model.assistant.name).type(.button)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(.ink2)
            }
            .foregroundStyle(.ink).padding(.horizontal, 16).frame(height: 40).background(.raised, in: .capsule)
        }
    }

    // MARK: the buttons

    /// A command is for a computer, so it is sent there first, and copied second.
    private var isCommand: Bool { model.assistant.command != nil }

    private var links: [Question.Link] {
        let key = Question.Link(text: .guideNoNumber, end: .guideUseKey) { isKeyOpen = true }
        return isCommand ? [key] : [key, Question.Link(end: .guideComputerIos, action: share)]
    }

    private var title: LocalizedStringResource {
        if isCommand { return .guideCommandSend }
        if isCopied { return .commonCopied }
        return model.assistant.page == nil ? .homeAddressCopy : .guideGoIos(ai: model.assistant.name)
    }

    private func first() {
        if isCommand { return share() }
        copy()
        if let page = model.assistant.pageInBrowser { UIApplication.shared.open(page) }
    }

    /// No secret: whoever has it still has to ask here.
    private var address: String { model.secrets.signInAddress }
    private var text: String { model.assistant.command?(address) ?? address }

    private func copy() {
        UIPasteboard.general.string = text
        (isCopied, given) = (true, .signIn)
    }

    /// With the page to open there.
    private func share() {
        ShareSheet.show([model.assistant.page?.absoluteString, text].compactMap(\.self).joined(separator: "\n"))
        given = .signIn
    }

    // MARK: what the owner will see

    @ViewBuilder private var art: some View {
        switch model.assistant {
        case .chatGPT: Shots(steps: Shot.chatGPT)
        case .other: NumberedLines(lines: [.guideOther1, .guideOther2, .guideOther3]).padding(.horizontal, 4).frame(maxHeight: .infinity)
        // The address on its own line, and no new line after the hyphens of a flag.
        case .claudeCode, .codex: Command(text: text.replacing("-", with: "-\u{2060}").replacing(" https", with: "\nhttps"))
        }
    }
}

private struct Command: View {
    let text: String

    var body: some View {
        Text(verbatim: text).type(.code).foregroundStyle(.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.vertical, 18).background(.raised, in: .rect(cornerRadius: 22))
            .frame(maxHeight: .infinity)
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
