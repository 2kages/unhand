import SwiftUI

/// The local network, before anything else: Settings shows Developer Mode only once an app offers to pair, and the first offer brings
/// iOS's question. So the button starts the offer.
struct LocalStep: View {
    let model: AppModel
    let flow: SetupFlow
    @State private var isOnWifi: Bool?

    var body: some View {
        let isDenied = model.pairingProblem == "local-network"
        StagePage(trouble: .pairing(model, isOnWifi: isOnWifi), title: .obLocalTitle, text: .obLocalBody) {
            Emblem(symbol: "wifi")
        } dock: {
            if isDenied, !model.isOffering {
                Button(action: SettingsApp.openOwnPage) { Text(.commonOpenSettings) }.buttonStyle(.primary)
                Button(action: offer) { Text(.commonRetry) }.buttonStyle(.plainInk)
            } else {
                Button(action: offer) { Text(.commonContinue) }
                    .buttonStyle(.primary(isBusy: model.isOffering)).disabled(model.isOffering || isOnWifi == false)
            }
        }
        .stepBar(flow, back: {
            flow.go(.welcome)
            model.cancelPairing()
        })
        .task { for await isOn in model.services.wifi() { isOnWifi = isOn } }
        .sensoryFeedback(.error, trigger: model.pairingProblem) { $1 != nil }
    }

    private func offer() { Task { if await flow.offer() { flow.next() } } }
}

/// Developer Mode. It restarts the phone, so what comes after it is said here as well: nothing can call the owner back.
struct DeveloperStep: View {
    let model: AppModel
    let flow: SetupFlow
    /// The owner has been sent to Settings.
    @State private var isAway = Demo.isAway
    @State private var isLeaving = false
    @Environment(\.scenePhase) private var phase

    var body: some View {
        StagePage(title: .obDevTitle(page: developerModePage), text: isAway ? nil : .obDevBody, waiting: isAway ? .obPairWaiting : nil,
                  question: isAway ? .init(.obPairMissingTitle, .obPairMissingBody) : .init(.obDevWhyTitle, .obDevWhyBody)) {
            Shots(shots: Shot.developerMode, lines: [.shotSearch, .shotDevRestart, .shotDevTurnOn])
        } dock: {
            Button {
                Task {
                    guard await isOffered() else { return }
                    model.leaveForDeveloperMode()
                    isAway = true
                    SettingsApp.open(copying: developerModePage)
                }
            } label: { Text(.obDevGo) }.buttonStyle(.primary)
            Button { flow.next() } label: { Text(.obDevAlready) }.buttonStyle(.plainInk)
        }
        .stepBar(flow, back: {
            isLeaving = true
            flow.go(.welcome)
            model.cancelPairing()
        })
        // The page is in Settings only while this app offers to pair, and an offer ends after four minutes.
        .task(id: phase == .active && !model.isOffering) {
            guard phase == .active, !model.isOffering, !model.isPaired, !isLeaving else { return }
            // The page before says what is in the way.
            if let problem = model.pairingProblem, problem != "stopped" { return flow.go(.local) }
            _ = await flow.offer()
        }
    }

    /// With a pairing there is nothing to offer: the owner is here to read.
    private func isOffered() async -> Bool { model.isPaired ? true : await flow.offer() }
}

/// Pairs the phone with itself.
struct PairStep: View {
    let model: AppModel
    let flow: SetupFlow
    /// Whether to pair although it is paired.
    var isAgain = false
    @State private var isAway = Demo.isAway
    @State private var isOnWifi: Bool?

    var body: some View {
        // Only for the owner who goes back to it: once it is done, the next step comes by itself.
        let isDone = !model.isOffering && model.isPaired && !isAgain && model.status?.phone != "pairing-rejected"
        let isWaiting = isAway && model.isOffering, isDenied = model.pairingProblem == "local-network"
        StagePage(trouble: isDone ? nil : .pairing(model, isOnWifi: isOnWifi), title: isDone ? .obPairOn : .obPairTitle,
                  text: isDone || isWaiting ? nil : .obPairBody(page: developerModePage), waiting: isWaiting ? .obPairWaiting : nil,
                  question: isWaiting ? .init(.obPairMissingTitle, .obPairMissingBody) : nil) {
            Shots(shots: Shot.pair, lines: [.shotSearch, .shotPairRow])
        } dock: {
            if isDone {
                Button { flow.next() } label: { Text(.commonContinue) }.buttonStyle(.primary)
            } else if isDenied, !model.isOffering {
                Button(action: SettingsApp.openOwnPage) { Text(.commonOpenSettings) }.buttonStyle(.primary)
                Button { Task { _ = await flow.offer() } } label: { Text(.commonRetry) }.buttonStyle(.plainInk)
            } else {
                Button {
                    Task {
                        guard await flow.offer() else { return }
                        isAway = true
                        SettingsApp.open(copying: developerModePage)
                    }
                } label: { Text(.commonOpenSettings) }
                    .buttonStyle(.primary(isBusy: model.step == .offering)).disabled(model.step == .offering || isOnWifi == false)
            }
        }
        .stepBar(flow, back: isAgain ? nil : { flow.go(model.isNeedless(.developer) ? .welcome : .developer) })
        .task { for await isOn in model.services.wifi() { isOnWifi = isOn } }
        .sensoryFeedback(.error, trigger: model.pairingProblem) { $1 != nil }
    }
}

/// The step alone, from Settings and from Home when iPhone no longer takes the pairing it has.
struct PairAgainView: View {
    let model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PairStep(model: model, flow: SetupFlow(step: .pair, go: { _ in }, offer: { await model.offer { dismiss() } }, next: {}, later: {}, close: {
                model.cancelPairing()
                dismiss()
            }, isGuide: true, title: .settingsPairAgain), isAgain: true)
        }
    }
}

@MainActor private extension Trouble {
    /// Why it can't pair now.
    static func pairing(_ model: AppModel, isOnWifi: Bool?) -> Self? {
        if isOnWifi == false { return Self(text: explain("no-wifi"), isWait: true, icon: "wifi") }
        // Without Wi-Fi it failed, but there is Wi-Fi now.
        guard let problem = model.pairingProblem, problem != "no-wifi", !model.isOffering else { return nil }
        return Self(text: explain(problem))
    }
}

@MainActor private enum SettingsApp {
    /// No link leads further than to the first page, so the name of the page goes along, to paste into the search.
    static func open(copying page: String) {
        UIPasteboard.general.string = page
        UIApplication.shared.open(URL(string: "App-prefs:")!)
    }

    static func openOwnPage() { UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!) }
}
