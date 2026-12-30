import SwiftUI

/// The first start: the VPN, Apple's package, and the phone's own control service.
struct StartStep: View {
    let model: AppModel
    let flow: SetupFlow

    var body: some View {
        let (at, condition) = progress, isReady = at == 3
        StepPage(flow: flow) {
            Intro(title: isReady ? .obStartReady : .obStartTitle, text: isReady || condition.mark != .busy ? nil : .obStartWait)
            StepsCard(steps: names.indices.map { leg($0, at: at, condition) })
        } dock: {
            Button { flow.next() } label: { Text(.commonContinue) }.buttonStyle(.primary).disabled(!isReady)
        }
        .sensoryFeedback(.success, trigger: isReady) { $1 }
        .sensoryFeedback(.error, trigger: condition.mark) { $1 == .fail }
    }

    private let names: [LocalizedStringResource] = [.obStartVpn, .obStartImage, .obStartPhone]

    /// Which leg is going on or broken, and how it is doing.
    private var progress: (Int, Condition) {
        let control = model.control
        if control.mark == .live { return (3, control) }
        guard let phone = model.status?.phone else { return (0, control) }
        // Whether the package is there shows once the phone's service answers, or says why not.
        if model.problem != nil || (!model.isImageLoaded && ["checking", "developer-image-missing", "restart-needed"].contains(phone)) { return (1, control) }
        return (2, control)
    }

    private func leg(_ index: Int, at: Int, _ condition: Condition) -> StepsCard.Step {
        var step = StepsCard.Step(mark: index < at ? .passed : index > at ? .next(index + 1) : condition.mark, title: String(localized: names[index]))
        if index == 1 { step.detail = String(localized: .obStartImageBody) }
        guard index == at, condition.mark != .busy else { return step }
        step.detail = condition.detail
        step.fix = switch condition.fix {
        case .retry: (.commonRetry, { Task { await model.retry() } })
        case .pairAgain: (.settingsPairAgain, { flow.go(.pair) })
        case nil: nil
        }
        return step
    }
}
