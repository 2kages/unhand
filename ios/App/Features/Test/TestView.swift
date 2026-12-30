import SwiftUI

struct TestView: View {
    @State private var test: SelfTest
    @State private var round = 0

    init(model: AppModel) { _test = State(initialValue: SelfTest(model)) }

    var body: some View {
        Page {
            Text(test.isRunning ? .testRunning : test.hasPassed ? .testPassed : .testFailed).type(.title).foregroundStyle(.ink)
                .padding(.vertical, 6).accessibilityAddTraits(.isHeader)
            TestPanel(test: test, round: round)
            Button { round += 1 } label: { Text(.commonRetry) }.buttonStyle(.secondary).disabled(test.isRunning)
        }
        .pageTitle(.testTitle)
    }
}

/// The button to press, and the parts that a command goes through. Runs by itself, and again with each new `round`.
struct TestPanel: View {
    let test: SelfTest
    let round: Int

    var body: some View {
        TestTarget(test: test).padding(.vertical, 30).frame(maxWidth: .infinity).modifier(CardSurface())
        Footer(.testBody)
        StepsCard(steps: test.legs.map { .init(mark: $0.mark, title: String(localized: $0.title), detail: $0.why) }, rest: .cut, titleStyle: .bodyMedium)
            .task(id: round) { await test.run() }
            .sensoryFeedback(trigger: test.isRunning) { _, isRunning in isRunning ? nil : test.hasPassed ? .success : .error }
    }
}

/// The button that gets pressed.
struct TestTarget: View {
    let test: SelfTest
    var isLarge = false

    var body: some View {
        Button { test.pressed() } label: {
            VStack(spacing: 10) {
                Circle().strokeBorder(test.isPressed ? .liveFill : .outline, lineWidth: isLarge ? 4 : 3).frame(width: isLarge ? 96 : 64)
                    .overlay { if test.isPressed { Circle().fill(.liveFill).frame(width: isLarge ? 44 : 28) } }
                    .accessibilityHidden(true)
                // The words stay until the end: the AI looks for them, and the owner may press this as well.
                Text(test.hasPassed ? .testPressed : .testTarget).type(.headline).foregroundStyle(test.hasPassed ? .live : .ink)
            }
            .padding(.horizontal, 16)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .animation(Motion.change, value: test.isPressed)
    }
}
