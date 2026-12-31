import SwiftUI

/// Developer Mode. It restarts the phone, so what comes after it is said here as well: nothing can call the owner back.
struct DeveloperStep: View {
    let model: AppModel
    let flow: SetupFlow
    @State private var isLeaving = false
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ShotsPage(title: .obDevTitle(page: developerModePage.replacing("Developer Mode", with: "Developer\u{A0}Mode")), shots: Shot.developerMode) {
            Button {
                Task {
                    guard await isOffered() else { return }
                    model.leaveForDeveloperMode()
                    SettingsApp.open(copying: developerModePage)
                }
            } label: { Text(.obDevGo) }
                .buttonStyle(.primary)
                .help([.init(.obPairMissingTitle, .obPairMissingBody), .init(.obDevWhyTitle, .obDevWhyBody)], more: .init(text: .obDevAlreadyIos, action: flow.next))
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
    @State private var isOnWifi: Bool?

    var body: some View {
        // Only for the owner who goes back to it: once it is done, the next step comes by itself.
        let isDone = !model.isOffering && model.isPaired && !isAgain && model.status?.phone != "pairing-rejected"
        PairingPage(model: model, isOnWifi: isDone ? nil : isOnWifi) { Task { _ = await flow.offer() } } step: {
            if isDone {
                StagePage(title: .obPairOn) { BigMark() } dock: { Button { flow.next() } label: { Text(.commonContinue) }.buttonStyle(.primary) }
            } else {
                ShotsPage(title: isAgain ? .settingsPairAgain : .obPairTitle, shots: Shot.pair, problem: model.pairingTrouble) {
                    let button = Button {
                        Task { if await flow.offer() { SettingsApp.open(copying: developerModePage) } }
                    } label: { Text(.commonOpenSettings) }
                        .buttonStyle(.primary(isBusy: model.step == .offering)).disabled(model.step == .offering)
                    if isAgain { button } else { button.help([.init(.obPairMissingTitle, .obPairMissingBody)]) }
                }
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
            }, isGuide: true, isAlone: true), isAgain: true)
        }
    }
}

/// A step that pairs, or what has to come before it: Wi-Fi, and iOS's permission for the local network.
struct PairingPage<Step: View>: View {
    let model: AppModel
    /// Nil: not known yet, or it doesn't matter.
    let isOnWifi: Bool?
    let retry: () -> Void
    @ViewBuilder let step: Step

    var body: some View {
        if isOnWifi == false {
            FaultPage(fault: Condition(mark: .wait, title: .obWifiTitle, symbol: "wifi"), waiting: .obWifiWait) {}
        } else if model.pairingProblem == "local-network", !model.isOffering {
            FaultPage(fault: Condition(mark: .fail, title: .obLocalTitle, detail: explain("local-network"), symbol: "wifi")) {
                Button(action: SettingsApp.openOwnPage) { Text(.commonOpenSettings) }.buttonStyle(.primary)
                Button(action: retry) { Text(.commonRetry) }.buttonStyle(.plainInk)
            }
        } else {
            step
        }
    }
}

extension AppModel {
    /// Why it didn't pair, for the page of the step itself. Without Wi-Fi it failed, but there is Wi-Fi now.
    var pairingTrouble: String? { isOffering || pairingProblem == "no-wifi" ? nil : pairingProblem.map(explain) }
}

@MainActor enum SettingsApp {
    /// No link leads further than to the first page, so the name of the page goes along, to paste into the search.
    static func open(copying page: String? = nil) {
        if let page { UIPasteboard.general.string = page }
        UIApplication.shared.open(URL(string: "App-prefs:")!)
    }

    static func openOwnPage() { UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!) }
}
