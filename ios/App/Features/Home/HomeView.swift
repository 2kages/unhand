import SwiftUI

/// The first pages of the app after setting up.
enum Tab: Hashable { case control, history, ai, settings }

/// The pages inside a tab.
enum Route: Hashable {
    case conversation(Conversation), add, talk, privacy, licences, licence(Licence)
}

/// The app after setting up: four tabs.
struct HomeView: View {
    let model: AppModel
    @State private var tab = Demo.tab
    @State private var history = Demo.path(.history)
    @State private var ai = Demo.path(.ai)
    @State private var settings = Demo.path(.settings)
    @State private var conversations: [Conversation]?
    @State private var isPairingAgain = Demo.shows("set-pair")

    init(model: AppModel) {
        self.model = model
        let look = UITabBarAppearance()
        for item in [look.stackedLayoutAppearance, look.inlineLayoutAppearance, look.compactInlineLayoutAppearance] {
            item.normal.badgeBackgroundColor = UIColor(.wait)
            item.selected.badgeBackgroundColor = UIColor(.wait)
        }
        UITabBar.appearance().standardAppearance = look
    }

    var body: some View {
        let users = conversations.map { User.all(grants: model.status?.grants ?? [], history: $0, cut: model.cut) }
        TabView(selection: $tab) {
            SwiftUI.Tab(value: Tab.control) {
                ControlView(model: model, last: conversations?.first, open: open) { isPairingAgain = true }
            } label: { label(.tabControl, "switch.2") }
            SwiftUI.Tab(value: Tab.history) {
                stack($history) { HistoryView(model: model, conversations: $conversations, open: open) }
            } label: { label(.tabHistory, "clock.arrow.circlepath") }
            SwiftUI.Tab(value: Tab.ai) {
                stack($ai) { AIView(model: model, users: users) { ai.append($0) } seeHistory: { open(nil) } }
            } label: { label(.tabAi, "bubble.left.and.text.bubble.right") }
                // The owner has something to do there: a dot, in the colour of `Mark.wait`.
                .badge(users?.isEmpty == true ? Text(verbatim: " ") : nil)
            SwiftUI.Tab(value: Tab.settings) {
                stack($settings) { SettingsView(model: model) { settings.append($0) } pairAgain: { isPairingAgain = true } }
            } label: { label(.tabSettings, "gearshape") }
        }
        .task(id: Reading(calls: model.status?.calls, language: .now)) { 
            conversations = await model.services.history.all()
            if conversations?.isEmpty == false { model.finishIfUsed() }
        }
        .fullScreenCover(isPresented: $isPairingAgain) { PairAgainView(model: model) }
    }

    /// Titles are in the language they were read in.
    private struct Reading: Equatable { let calls: Int?, language: Language }

    private func label(_ text: LocalizedStringResource, _ symbol: String) -> some View {
        Label { Text(verbatim: say(text)) } icon: { Image(systemName: symbol) }
    }

    /// Goes to the history, or to one conversation there.
    private func open(_ conversation: Conversation?) {
        history = conversation.map { [.conversation($0)] } ?? []
        tab = .history
    }

    private func stack(_ path: Binding<[Route]>, @ViewBuilder _ first: () -> some View) -> some View {
        NavigationStack(path: path) {
            first().withoutBar().navigationDestination(for: Route.self) { page($0, path) }
        }
    }

    @ViewBuilder private func page(_ route: Route, _ path: Binding<[Route]>) -> some View {
        switch route {
        case .conversation(let conversation): ConversationView(model: model, conversation: conversation)
        case .add: AddPage(model: model) { path.wrappedValue.removeAll() }
        case .talk: TalkView(model: model)
        case .privacy: PrivacyView(keep: model.keep, hasPasscode: model.secrets.passcode != nil)
        case .licences: LicencesView { path.wrappedValue.append($0) }
        case .licence(let licence): LicenceView(licence: licence)
        }
    }
}

/// The name of the app in the bar.
enum Wordmark {
    static var item: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Image(.wordmark).resizable().scaledToFit().frame(height: 26).fixedSize().accessibilityLabel(Text(.commonApp))
        }
        .sharedBackgroundVisibility(.hidden)
    }
}
