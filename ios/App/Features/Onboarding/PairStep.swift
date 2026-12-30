import SwiftUI

/// Pairs the phone with itself.
struct PairStep: View {
    let model: AppModel
    let flow: SetupFlow
    /// Whether to pair although it is paired.
    var isAgain = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        let isOffered = model.step == .offered, isPairing = isOffered || model.step == .offering
        if !isPairing, model.isPaired, !isAgain, model.status?.phone != "pairing-rejected" {
            paired
        } else {
            StepPage(flow: flow, back: isPairing || isAgain ? nil : .check) {
                Intro(title: isOffered ? .obPairGoTitle : .obPairTitle, text: isOffered ? .obPairGoBody : .obPairBody)
                if let problem = model.pairingProblem {
                    Note(kind: .fail, icon: "exclamationmark.circle", text: explain(problem)) {
                        if problem == "local-network" {
                            Button { openURL(URL(string: UIApplication.openSettingsURLString)!) } label: { Text(.commonOpenSettings) }
                                .buttonStyle(.onNote).padding(.top, 10)
                        }
                    }
                } else if isBack {
                    Note(.live, "clock.arrow.circlepath", title: .obPairBackTitle, .obPairBackBody(page: developerModePage))
                }
                StepsCard(steps: isOffered ? stepsInSettings : steps)
                if isOffered {
                    Note(.neutral, "questionmark.circle", title: .obPairMissingTitle, .obPairMissingBody)
                } else if !isBack {
                    Note(.neutral, "info.circle", title: .obPairRestartTitle, .obPairRestartBody(page: developerModePage))
                }
            } dock: {
                dock(isOffered: isOffered, isPairing: isPairing)
            }
            .sensoryFeedback(.error, trigger: model.pairingProblem) { $1 != nil }
        }
    }

    /// The app was closed at this step: most likely the phone has just restarted with Developer Mode on.
    private var isBack: Bool { model.resumed == .pair && !model.isPaired && model.step != .offered && model.pairingProblem == nil }

    /// What will happen.
    private var steps: [StepsCard.Step] {
        [
            .init(mark: .current(1), title: String(localized: .obPairS1), detail: String(localized: .obPairS1Body), drawing: AnyView(DrawnQuestion(question: .obPairAsk))),
            .init(mark: .next(2), title: String(localized: .obPairS2(page: developerModePage)), detail: String(localized: .obPairS2Body)),
            .init(mark: .next(3), title: String(localized: .obPairS3)),
        ]
    }

    /// While Settings shows this app: what to do there.
    private var stepsInSettings: [StepsCard.Step] {
        [
            .init(mark: .current(1), title: String(localized: .obPairGo1(page: developerModePage)), detail: String(localized: .obPairGo1Body),
                  drawing: AnyView(search)),
            .init(mark: .next(2), title: String(localized: .obPairGo2), detail: String(localized: .obPairGo2Body)),
            .init(mark: .next(3), title: String(localized: .obPairGo3), detail: String(localized: .obPairGo3Body), drawing: AnyView(page)),
        ]
    }

    private var search: some View {
        Drawing {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").font(.system(size: 14, weight: .medium)).foregroundStyle(.ink3)
                Text(verbatim: developerModePage).type(.detail).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 12).frame(height: 36).background(.surface, in: .capsule)
        }
    }

    private var page: some View {
        Drawing {
            DrawnEntry(name: developerModePage) {
                Capsule().fill(.liveFill).frame(width: 50, height: 22).overlay(alignment: .trailing) { Capsule().fill(.white).frame(width: 30, height: 18).padding(2) }
            }
            DrawnEntry("Pair with PhoneConnector", symbol: "chevron.right")
        }
    }

    @ViewBuilder private func dock(isOffered: Bool, isPairing: Bool) -> some View {
        if isOffered {
            HStack(spacing: 10) {
                Node(mark: .busy)
                Text(.obPairWaiting).type(.detail).foregroundStyle(.ink2).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 4).padding(.bottom, 6)
            // No link leads further than to the first page of Settings, so the name of the page goes along, to paste into the search.
            Button {
                UIPasteboard.general.string = developerModePage
                openURL(URL(string: "App-prefs:")!)
            } label: { Text(.obPairGo) }.buttonStyle(.primary)
            Button { model.cancelPairing() } label: { Text(.commonCancel) }.buttonStyle(.plainInk)
        } else {
            Button { Task { if await model.pair() { flow.next() } } } label: { Text(isPairing ? .obPairPreparing : .obPairStart) }
                .buttonStyle(.primary(isBusy: isPairing)).disabled(isPairing)
        }
    }

    /// Only for the owner who goes back to it: once it is done, the next step comes by itself.
    private var paired: some View {
        StepPage(flow: flow) {
            BigNode(mark: .passed)
            Intro(title: .obPairDoneTitle, text: .obPairDoneBody)
        } dock: {
            Button { flow.next() } label: { Text(.commonContinue) }.buttonStyle(.primary)
        }
    }
}

/// The step alone, from Settings and from Home when iPhone no longer takes the pairing it has.
struct PairAgainView: View {
    let model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PairStep(model: model, flow: SetupFlow(step: .pair) { _ in dismiss() } later: {} close: {
                model.cancelPairing()
                dismiss()
            }.with(isGuide: true, title: .settingsPairAgain), isAgain: true)
        }
    }
}
