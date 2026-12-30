import SwiftUI

/// How something is doing.
enum Mark: Hashable {
    case live, passed, busy, wait, fail, off, unknown
    /// A step: to come, or the present one, with its number.
    case next(Int), current(Int)

    /// The colour of the words beside it.
    var color: Color {
        switch self {
        case .live, .passed: .live
        case .wait: .wait
        case .fail: .fail
        default: .ink2
        }
    }
}

/// A `Mark` as it is drawn on the line: the dot of a touch.
struct Node: View {
    let mark: Mark
    /// With each new value a ring leaves the dot: the AI has touched the phone.
    var touches = 0

    var body: some View {
        ZStack {
            switch mark {
            case .live:
                ring(.liveFill)
                Circle().fill(.liveFill).frame(width: 10, height: 10)
                TouchRing(touches: touches)
            case .passed: disc(.liveFill) { glyph("checkmark", .onLive) }
            case .fail: disc(.fail) { glyph("xmark", .surface) }
            case .busy: ProgressView().controlSize(.small).tint(.ink2)
            case .wait: ring(.wait); text("!", .wait)
            case .unknown: ring(.outline); text("?", .ink2)
            case .off: ring(.outline)
            case .next(let number): ring(.outline); text("\(number)", .ink2)
            case .current(let number): ring(.ink); text("\(number)", .ink)
            }
        }
        .frame(width: 24, height: 24)
        .animation(Motion.change, value: mark)
        .accessibilityHidden(true)
    }

    private func ring(_ color: Color) -> some View { Circle().strokeBorder(color, lineWidth: 2).frame(width: 22, height: 22) }
    private func disc(_ color: Color, @ViewBuilder inside: () -> some View) -> some View {
        Circle().fill(color).frame(width: 22, height: 22).overlay(content: inside)
    }
    private func glyph(_ name: String, _ color: Color) -> some View { Image(systemName: name).font(.system(size: 11, weight: .bold)).foregroundStyle(color) }
    private func text(_ text: String, _ color: Color) -> some View { Text(verbatim: text).font(.custom("Geist-SemiBold", fixedSize: 12)).foregroundStyle(color) }
}

private struct TouchRing: View {
    let touches: Int
    @Environment(\.accessibilityReduceMotion) private var isStill
    @State private var isGone = true

    var body: some View {
        Circle().stroke(.liveFill, lineWidth: 2).frame(width: 22, height: 22)
            .scaleEffect(isGone && !isStill ? 2.2 : 1)
            .opacity(isGone ? 0 : 0.5)
            .onChange(of: touches) { before, now in
                guard now > before else { return }
                isGone = false
                withAnimation(isStill ? Motion.fade : Motion.touch) { isGone = true }
            }
    }
}

/// A node that fills the upper part of a page.
struct BigNode: View {
    let mark: Mark
    var body: some View { Node(mark: mark).scaleEffect(3, anchor: .topLeading).frame(width: 72, height: 72, alignment: .topLeading).padding(.top, 120).padding(.bottom, 24) }
}
