import SwiftUI

/// The AIs to pick from. They are not equals, and the line below each name says so.
struct AssistantList: View {
    let pick: (Assistant) -> Void

    var body: some View {
        Card(inset: 16) {
            ForEach(Assistant.allCases, id: \.self) { assistant in
                Button { pick(assistant) } label: {
                    Row(title: assistant.name, isStrong: true, detail: String(localized: assistant.detail), end: .screen) {}
                }
            }
        }
        .buttonStyle(.row)
    }
}

/// How to add the address to one AI. What a step needs stands in the step.
struct AddSteps: View {
    let assistant: Assistant
    let address: String
    @Environment(\.openURL) private var openURL

    var body: some View {
        StepsCard(steps: steps)
        Note(assistant.command == nil ? .wait : .neutral, "info.circle", assistant.note)
    }

    private var steps: [StepsCard.Step] {
        if let command = assistant.command {
            return [
                .init(mark: .next(1), title: String(localized: .guideCommand), controls: AnyView(AddressView(address: address, command: command))),
                .init(mark: .next(2), title: String(localized: .guideCommandRun), detail: String(localized: .guideCommandRunBody)),
            ]
        }
        let first = StepsCard.Step(mark: .next(1), title: String(localized: .guideAddress), detail: String(localized: .obConnectComputer),
                                   controls: AnyView(AddressView(address: address)))
        return [first] + assistant.steps.enumerated().map { index, step in
            .init(mark: .next(index + 2), title: String(localized: step), isSentence: true, controls: index == 0 ? open : nil)
        }
    }

    private var open: AnyView? {
        assistant.page.map { page in
            AnyView(Button { openURL(page.url) } label: { Label { Text(.guideOpen(site: page.site)) } icon: { Image(systemName: "arrow.up.right") } }.buttonStyle(.small))
        }
    }
}

/// "Add to your AI" on Home: the list, and then a page for one of them.
struct GuideView: View {
    let pick: (Assistant) -> Void
    var body: some View { Page { AssistantList(pick: pick) }.pageTitle(.guideTitle) }
}

struct AddView: View {
    let assistant: Assistant
    let address: String
    var body: some View { Page { AddSteps(assistant: assistant, address: address) }.pageTitle(assistant.addTitle) }
}
