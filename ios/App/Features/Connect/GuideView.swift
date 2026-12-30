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

    var body: some View {
        StepsCard(steps: steps)
        Note(assistant.command == nil ? .wait : .neutral, "info.circle", assistant.note)
    }

    private var steps: [StepsCard.Step] {
        let give = AnyView(AddressView(address: address, assistant: assistant))
        if assistant.command != nil {
            return [
                .init(mark: .next(1), title: String(localized: .guideCommand), controls: give),
                .init(mark: .next(2), title: String(localized: .guideCommandRun), detail: String(localized: .guideCommandRunBody)),
            ]
        }
        let first = StepsCard.Step(mark: .next(1), title: String(localized: .guideAddress),
                                   detail: assistant.page.map { String(localized: .obConnectComputer(site: $0.site)) }, controls: give)
        return [first] + assistant.steps.enumerated().map { index, step in
            .init(mark: .next(index + 2), title: String(localized: step), isSentence: true, drawing: drawings.indices.contains(index) ? drawings[index] : nil)
        }
    }

    /// What to look for on the page of the AI, with the names as that page has them. Gemini's we haven't seen.
    private var drawings: [AnyView] {
        switch assistant {
        case .chatGPT: [
            AnyView(Drawing { DrawnEntry("Add custom MCP server", symbol: "chevron.right") }),
            AnyView(Drawing {
                DrawnEntry("Server URL", value: Shared.relayHost + "…")
                DrawnEntry("Authentication", value: "No authentication")
            }),
            AnyView(Drawing {
                DrawnEntry("I understand", symbol: "checkmark")
                DrawnEntry("Create as a plugin")
            }),
        ]
        case .claude: [
            AnyView(Drawing { DrawnEntry("Add custom connector", symbol: "chevron.right") }),
            AnyView(Drawing { DrawnEntry("Sign-in method", value: "No sign-in") }),
        ]
        default: []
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
