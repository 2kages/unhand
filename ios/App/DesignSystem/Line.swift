import SwiftUI

/// A stretch of the line between two nodes.
enum Stretch {
    case none
    /// Between steps still to come.
    case plain
    /// Commands can pass here.
    case live
    /// They can't.
    case cut
}

/// One part of the line: a node at the left, the stretches above and below it, and what belongs to it.
struct LinePart<Mark: View, Content: View>: View {
    let above: Stretch, below: Stretch
    /// How far down the line it is, as the line fills from the top.
    var order = 0
    /// From the top to the node.
    var top: CGFloat = 14
    var nodeHeight: CGFloat = 24
    @ViewBuilder let node: Mark
    @ViewBuilder let content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 14).padding(.bottom, 6)
            .padding(.leading, Layout.rail + Layout.railGap)
            .background(alignment: .topLeading) {
                VStack(spacing: 0) {
                    StretchView(kind: above, order: order * 2).frame(height: top)
                    node.frame(height: nodeHeight)
                    StretchView(kind: below, order: order * 2 + 1).frame(minHeight: 6, maxHeight: .infinity)
                }
                .frame(width: Layout.rail)
            }
    }
}

private struct StretchView: View {
    let kind: Stretch
    let order: Int
    @Environment(\.accessibilityReduceMotion) private var isStill

    var body: some View {
        ZStack {
            Down().stroke(kind == .plain ? .hairline : .outline, style: StrokeStyle(lineWidth: 2, dash: kind == .plain ? [] : [3, 4]))
                .opacity(kind == .plain || kind == .cut ? 1 : 0)
            Rectangle().fill(.liveFill)
                .scaleEffect(y: kind == .live || isStill ? 1 : 0, anchor: .top)
                .opacity(kind == .live ? 1 : 0)
        }
        // It fills from the phone to the AI, but is cut at once: stopping has to look immediate.
        .animation(kind == .live ? (isStill ? Motion.fade : Motion.line.delay(Double(order) * 0.05)) : nil, value: kind)
        .frame(width: 2)
        .accessibilityHidden(true)
    }

    private struct Down: Shape {
        func path(in rect: CGRect) -> Path {
            Path { $0.move(to: CGPoint(x: rect.midX, y: rect.minY)); $0.addLine(to: CGPoint(x: rect.midX, y: rect.maxY)) }
        }
    }
}

/// Steps or legs down the line, in a card.
struct StepsCard: View {
    struct Step {
        let mark: Mark
        let title: String
        var detail: String?
        /// It says all in one sentence, and is no title.
        var isSentence = false
        var fix: (title: LocalizedStringResource, action: () -> Void)?
        var drawing: AnyView?
        /// What the step needs, with buttons in it.
        var controls: AnyView?
    }
    let steps: [Step]
    /// What the line is like where it isn't passed.
    var rest = Stretch.plain
    var titleStyle: TextStyle?

    var body: some View {
        let isTitled = steps.contains { $0.detail != nil || $0.drawing != nil || $0.controls != nil }
        VStack(spacing: 0) {
            ForEach(steps.indices, id: \.self) { index in
                let step = steps[index]
                LinePart(above: index == 0 ? .none : stretch(after: index - 1), below: index == steps.count - 1 ? .none : stretch(after: index), order: index) {
                    Node(mark: step.mark)
                } content: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(step.title).type(titleStyle ?? (isTitled && !step.isSentence ? .headline : .body)).foregroundStyle(.ink)
                        if let detail = step.detail { Text(detail).type(.detail).foregroundStyle(.ink2) }
                        if let drawing = step.drawing { drawing.padding(.top, 8) }
                        if let controls = step.controls { controls.padding(.top, 8) }
                        if let fix = step.fix { Button(action: fix.action) { Text(fix.title) }.buttonStyle(.small).padding(.top, 8) }
                    }
                    .accessibilityElement(children: step.fix == nil && step.controls == nil ? .combine : .contain)
                }
            }
        }
        .padding(EdgeInsets(top: 4, leading: 16, bottom: 12, trailing: 16))
        .modifier(CardSurface())
    }

    private func stretch(after index: Int) -> Stretch { steps[index].mark == .passed ? .live : rest }
}

/// A card for something that is not rows.
struct CardSurface: ViewModifier {
    func body(content: Content) -> some View { Card { content } }
}
