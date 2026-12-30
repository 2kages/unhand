import SwiftUI

extension EnvironmentValues {
    /// How large a drawing is: less than 1 where the page has little room. All sizes in it are multiplied by this, as its words
    /// would blur if it were scaled as a picture.
    @Entry var zoom: CGFloat = 1
}

/// The panel of a setup page with a drawing or a picture in it. It takes all the room that is left on the page.
struct StagePanel: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(14).frame(maxWidth: .infinity, maxHeight: .infinity).background(.raised, in: .rect(cornerRadius: Layout.card))
    }
}

/// Where iOS is about to ask: a plain sign of our own. Nothing of iOS is drawn.
struct Emblem: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol).font(.system(size: 56, weight: .medium)).foregroundStyle(.ink)
            .frame(width: 152, height: 152).background(.raised, in: .circle)
            .frame(maxWidth: .infinity, minHeight: 172, maxHeight: .infinity)
            .accessibilityHidden(true)
    }
}

/// The end of something: it worked, or it did not.
struct BigMark: View {
    let isGood: Bool

    var body: some View {
        Image(systemName: isGood ? "checkmark" : "xmark").font(.system(size: 42, weight: .semibold)).foregroundStyle(isGood ? .onLive : .fail)
            .frame(width: 108, height: 108).background(isGood ? .liveFill : .failSoft, in: .circle)
            .frame(maxWidth: .infinity, minHeight: 128, maxHeight: .infinity)
            .accessibilityHidden(true)
    }
}

/// What to do, line by line, where there is no picture.
struct NumberedLines: View {
    let lines: [LocalizedStringResource]
    var style = TextStyle.headline
    var size: CGFloat = 28
    var spacing: CGFloat = 18

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            ForEach(lines.indices, id: \.self) { index in
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    NumberDisc(number: index + 1, size: size)
                    Text(lines[index]).type(style).foregroundStyle(.ink).frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

struct NumberDisc: View {
    let number: Int, size: CGFloat

    var body: some View {
        Text(verbatim: "\(number)").font(.custom("Geist-SemiBold", fixedSize: size / 2)).foregroundStyle(.onInk)
            .frame(width: size, height: size).background(.ink, in: .circle)
    }
}

/// A request, as in the chat of an AI.
struct DrawnRequest: View {
    let text: LocalizedStringResource
    @Environment(\.zoom) private var zoom

    var body: some View {
        let round = 20 * zoom
        Text(text).type(.request, zoom: zoom).foregroundStyle(.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18 * zoom).padding(.vertical, 16 * zoom)
            .background(.surface, in: UnevenRoundedRectangle(topLeadingRadius: round, bottomLeadingRadius: 6 * zoom, bottomTrailingRadius: round, topTrailingRadius: round))
    }
}

/// What the AI did, on the line.
struct DrawnCalls: View {
    let calls: [(title: String, seconds: Double)]
    /// It comes out of what is above, and ends in the live node.
    var isWhole = false
    @Environment(\.zoom) private var zoom

    var body: some View {
        VStack(spacing: 0) {
            ForEach(calls.indices, id: \.self) { index in
                let isLast = index == calls.count - 1
                HStack(spacing: 14 * zoom) {
                    Text(calls[index].title).type(.body, zoom: zoom).foregroundStyle(.ink).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                    Text(.callSeconds(n: Call.seconds(calls[index].seconds))).type(.stamp, zoom: zoom).foregroundStyle(.ink3)
                }
                .padding(.vertical, 8 * zoom).frame(minHeight: 43 * zoom).padding(.leading, 38 * zoom)
                .background(alignment: .leading) {
                    VStack(spacing: 0) {
                        line.opacity(index == 0 && !isWhole ? 0 : 1)
                        if isLast, isWhole {
                            Circle().strokeBorder(.liveFill, lineWidth: 2 * zoom).frame(width: 22 * zoom, height: 22 * zoom)
                                .overlay { Circle().fill(.liveFill).frame(width: 10 * zoom, height: 10 * zoom) }
                        } else {
                            Circle().fill(.liveFill).frame(width: 8 * zoom, height: 8 * zoom).padding(.vertical, 2 * zoom)
                        }
                        line.opacity(isLast ? 0 : 1)
                    }
                    .frame(width: 24 * zoom)
                }
            }
        }
    }

    private var line: some View { Rectangle().fill(.liveFill).frame(width: 2 * zoom).frame(maxHeight: .infinity) }
}
