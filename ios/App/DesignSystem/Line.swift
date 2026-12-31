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

/// A card for something that is not rows.
struct CardSurface: ViewModifier {
    func body(content: Content) -> some View { Card { content } }
}
