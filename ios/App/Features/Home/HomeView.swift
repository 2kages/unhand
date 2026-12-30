import SwiftUI

/// The pages that Home leads to.
enum Route: Hashable {
    case guide, test, voice, history, settings, signIns, privacy, licences
    case add(Assistant), conversation(Conversation), call(Call), licence(Licence)
}

struct HomeView: View {
    let model: AppModel
    @State private var path = Demo.path
    @State private var conversations: [Conversation]?
    @State private var isPairingAgain = false

    var body: some View {
        NavigationStack(path: $path) {
            // A list, for the swipe that deletes a conversation. The other cards are rows of it as well.
            List {
                sentence
                if model.isSetupLater { finish }
                card { LineCard(model: model) { isPairingAgain = true } }
                card { TalkCard(model: model) { path.append(.voice) } }
                card {
                    Card {
                        Button { path.append(.guide) } label: { Row("plus.circle", .homeGuide, end: .screen) }
                        Button { path.append(.test) } label: { Row("hand.tap", .homeTest, end: .screen) }.disabled(!model.canTest)
                    }
                }
                RecentSection(conversations: $conversations) { path.append($0) }
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(Layout.cardGap)
            .contentMargins(.top, 0, for: .scrollContent)
            .environment(\.defaultMinListRowHeight, 0)
            .buttonStyle(.row)
            .scrollContentBackground(.hidden)
            .background(Color.page)
            .navigationTitle(Text(.commonApp))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Wordmark.item
                ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { path.append(.settings) } label: { Label { Text(.homeSettings) } icon: { Image(systemName: "gearshape") } }
                }
            }
            .navigationDestination(for: Route.self, destination: page)
        }
        .task(id: model.status?.calls) { conversations = await model.services.history.all() }
        .fullScreenCover(isPresented: $isPairingAgain) { PairAgainView(model: model) }
    }

    @ViewBuilder private func page(_ route: Route) -> some View {
        switch route {
        case .guide: GuideView { model.choose($0); path.append(.add($0)) } seePrivacy: { path.append(.privacy) }
        case .add(let assistant): AddPage(assistant: assistant, address: model.secrets.address).pageTitle(.guideTitle)
        case .test: TestView(model: model)
        case .voice: VoiceView()
        case .history: HistoryView(history: model.services.history, conversations: $conversations) { path.append($0) }
        case .conversation(let conversation): ConversationView(conversation: conversation) { path.append($0) }
        case .call(let call): CallView(call: call)
        case .settings: SettingsView(model: model) { path.append($0) }
        case .signIns: SignInsView(model: model)
        case .privacy: PrivacyView()
        case .licences: LicencesView { path.append($0) }
        case .licence(let licence): LicenceView(licence: licence)
        }
    }

    private var sentence: some View {
        Section {
            Text(model.sentence).type(.title).foregroundStyle(.ink)
                .contentTransition(.opacity).animation(Motion.change, value: model.sentence.key)
                .padding(.vertical, 6)
                .accessibilityAddTraits(.isHeader)
                .listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden)
        }
        .listSectionMargins(.horizontal, Layout.margin)
    }

    private var finish: some View {
        let step: LocalizedStringResource = switch model.setup {
        case .start: .homeFinishTest
        case .try: .homeFinishTry
        default: .homeFinishConnect
        }
        return card {
            Card {
                Button { model.resumeSetup() } label: {
                    Row("list.bullet.rectangle", .homeFinish, isStrong: true,
                        detail: .homeFinishBody(step: String(localized: step)), end: .screen)
                }
            }
        }
    }

    private func card(@ViewBuilder _ content: () -> some View) -> some View {
        Section { content().listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden) }
            .listSectionMargins(.horizontal, Layout.margin)
    }
}

/// "Hey Siri, AI", as a button.
private struct TalkCard: View {
    let model: AppModel
    let setUp: () -> Void
    @State private var isStarting = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        Card {
            Button {
                Task {
                    isStarting = true
                    defer { isStarting = false }
                    if await model.talkFromHome() { openURL(Talk.voice) }
                }
            } label: { Row("waveform", .homeTalk, isStrong: true, detail: isStarting ? .talkStarting : .homeTalkBody, end: .web) }
                .disabled(isStarting)
            Button(action: setUp) { Row("person.wave.2", .homeTalkSetup, end: .screen) }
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
