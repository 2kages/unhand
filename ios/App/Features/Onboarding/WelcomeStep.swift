import SwiftUI

struct WelcomeStep: View {
    let flow: SetupFlow

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Layout.cardGap) {
                Example()
                Intro(title: .obWelcomeTitle, text: .obWelcomeBody)
            }
            .padding(EdgeInsets(top: 4, leading: Layout.margin, bottom: 24, trailing: Layout.margin))
        }
        .defaultScrollAnchor(.bottom, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
        .background(Color.page)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 12) {
                Button { flow.next() } label: { Text(.obWelcomeStart) }.buttonStyle(.primary)
                Text(.obWelcomeFacts).type(.detail).foregroundStyle(.ink3).multilineTextAlignment(.center)
            }
            .padding(EdgeInsets(top: 4, leading: Layout.margin, bottom: 0, trailing: Layout.margin))
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Wordmark.item
            if flow.isGuide {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: flow.close) { Label { Text(.commonClose) } icon: { Image(systemName: "xmark") } }
                }
            }
        }
    }
}

/// What an AI does with one request, as History shows it.
private struct Example: View {
    private let calls: [(what: LocalizedStringResource, seconds: Double)] = [
        (.didOpen(app: String(localized: .obDemoApp)), 2.0), (.didTapOn(name: String(localized: .obDemoSearch)), 1.8),
        (.didType(text: String(localized: .obDemoTyped)), 5.8), (.didScroll, 1.5), (.didTapOn(name: String(localized: .obDemoFilter)), 1.8),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(String(localized: .obDoesAsk1).trimmingCharacters(in: ["“", "”"])).type(.body).foregroundStyle(.ink)
                .padding(.horizontal, 16).padding(.vertical, 11)
                .background(.raised, in: UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 6, bottomTrailingRadius: 20, topTrailingRadius: 20))
            VStack(spacing: 0) {
                ForEach(calls.indices, id: \.self) { index in
                    let isLast = index == calls.count - 1
                    LinePart(above: .live, below: isLast ? .none : .live, order: index, top: isLast ? 14 : 20, nodeHeight: isLast ? 24 : 12) {
                        if isLast { Node(mark: .live) } else { Circle().fill(.liveFill).frame(width: 8, height: 8) }
                    } content: {
                        HStack {
                            Text(calls[index].what).type(.body).foregroundStyle(.ink)
                            Spacer()
                            Text(.callSeconds(n: CallView.seconds(calls[index].seconds))).type(.stamp).foregroundStyle(.ink3)
                        }
                    }
                }
            }
        }
        .padding(EdgeInsets(top: 30, leading: 6, bottom: 14, trailing: 6))
        .accessibilityHidden(true)
    }
}
