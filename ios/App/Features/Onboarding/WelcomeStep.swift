import SwiftUI

/// What it is for. The only thing that is checked before the owner starts is iOS.
///
/// The step `local` is this page too: Settings shows Developer Mode only once an app offers to pair, and the first offer brings iOS's
/// question about the local network, over this page. Only what is in the way of it gets a page of its own.
struct WelcomeStep: View {
    let model: AppModel
    let flow: SetupFlow
    @State private var isListOpen = Demo.shows("ob-which")
    @State private var isLanguageOpen = Demo.shows("ob-welcome-lang")

    @State private var isOnWifi: Bool?

    private var isAsking: Bool { flow.step == .local }

    var body: some View {
        let isStuck = isAsking && (isOnWifi == false || (model.pairingProblem == "local-network" && !model.isOffering))
        Group {
            if isStuck {
                PairingPage(model: model, isOnWifi: isOnWifi, retry: { Task { await ask() } }) {}
                    .stepBar(flow, back: {
                        flow.go(.welcome)
                        model.cancelPairing()
                    })
            } else {
                page.toolbar { bar }
            }
        }
        // Again once there is Wi-Fi.
        .task(id: [isAsking, isOnWifi]) { if isAsking, isOnWifi != false, model.pairingProblem != "local-network" { await ask() } }
        .navigationBarTitleDisplayMode(.inline)
        .task { for await isOn in model.services.wifi() { isOnWifi = isOn } }
        .sensoryFeedback(.error, trigger: model.pairingProblem) { $1 != nil }
        .sheet(isPresented: $isListOpen) {
            SheetPage(.whichTitle) {
                Card(inset: 16) {
                    ForEach(Assistant.allCases) { Row(title: $0 == .other ? say(.whichOther) : $0.name, isStrong: true) {} }
                }
                Text(.whichChatgpt).type(.detail).foregroundStyle(.ink2)
                Button { if let page = Assistant.chatGPT.pageToOpen { UIApplication.shared.open(page) } } label: { Text(.whichCheck) }.buttonStyle(.secondary)
            }
        }
        .sheet(isPresented: $isLanguageOpen) { LanguageSheet() }
    }

    private func ask() async { if await flow.offer() { flow.next() } }

    @ViewBuilder private var page: some View {
        if model.services.canPair {
            StagePage(title: .obWelcomeTitleIos, text: isAsking ? model.pairingTrouble.map { "\($0)" } : nil) { Wish() } dock: {
                Button { if isAsking { Task { await ask() } } else { flow.next() } } label: { Text(.obWelcomeStartIos) }
                    .buttonStyle(.primary(isBusy: model.isOffering)).disabled(model.isOffering)
                Button { isListOpen = true } label: { Text(.obWelcomeWhichIos) }.buttonStyle(.plainInk)
            }
        } else {
            StagePage(title: .obOldTitle, text: .obOldBody) { BigMark(mark: .wait, symbol: "arrow.clockwise") } dock: {
                Button { SettingsApp.open() } label: { Text(.commonOpenSettings) }.buttonStyle(.primary)
            }
        }
    }

    @ToolbarContentBuilder private var bar: some ToolbarContent {
        Wordmark.item
        ToolbarItem(placement: .topBarTrailing) {
            if flow.isGuide {
                Button(action: flow.close) { Label { Text(.commonClose) } icon: { Image(systemName: "xmark") } }
            } else {
                Button { isLanguageOpen = true } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "globe").font(.system(size: 15, weight: .medium)).foregroundStyle(.ink2)
                        Text(verbatim: Language.now.name).type(.button)
                    }
                    .fixedSize()
                }
                .accessibilityLabel(Text("\(Text(.settingsLanguage)), \(Language.now.name)"))
            }
        }
    }
}

/// What the app does, in one picture: a wish, and the phone that carries it out. No words of an app in it.
private struct Wish: View {
    @Environment(\.zoom) private var zoom
    @Environment(\.colorScheme) private var scheme
    /// The map is drawn for a whole iPhone, and shown at this size.
    private let scale: CGFloat = 0.5

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            DrawnRequest(text: .obDemoAskIos, isWide: false)
            map.frame(width: 200).frame(minHeight: 110, maxHeight: .infinity)
                .colorMultiply(Color(white: scheme == .dark ? 0.86 : 1)) // or the phone's white edge is lost against it
                .clipShape(shape(27))
                .padding(EdgeInsets(top: 7, leading: 7, bottom: 0, trailing: 7))
                .background(.ink, in: shape(34))
                .frame(maxWidth: .infinity)
        }
        .padding([.horizontal, .top], 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.raised, in: .rect(cornerRadius: Layout.card))
        .accessibilityElement(children: .combine)
    }

    private func shape(_ radius: CGFloat) -> UnevenRoundedRectangle { UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius) }

    private var map: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.91, green: 0.93, blue: 0.90)))
            context.scaleBy(x: scale, y: scale)
            for (left, top, degrees) in [(-80.0, 300.0, -18.0), (-80, 470, 32), (120, 150, 74)] {
                var road = context
                road.translateBy(x: left + 350, y: top + 9)
                road.rotate(by: .degrees(degrees))
                road.fill(Path(CGRect(x: -350, y: -9, width: 700, height: 18)), with: .color(.white))
            }
            let pin = Color(white: 0.27)
            let dots: [(at: Double, y: Double, radius: Double, color: Color)] = [
                (101, 261, 15, .white), (101, 261, 11, pin), (301, 131, 15, .white), (301, 131, 11, pin),
                (222, 222, 48, .liveFill.opacity(0.26)), (222, 222, 26, .liveFill), // the tap
            ]
            for (x, y, radius, color) in dots {
                context.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius)), with: .color(color))
            }
        }
    }
}
