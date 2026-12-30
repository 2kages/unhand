import SwiftUI

/// One call: what the AI sent, and what it got.
struct CallView: View {
    let call: Call

    var body: some View {
        Page {
            Card(inset: 16) {
                fact(.callAt, call.at.formatted(date: .abbreviated, time: .standard))
                fact(.callTook, String(localized: .callSeconds(n: Self.seconds(Double(call.milliseconds) / 1000))))
                if let why = call.why { fact(.callWhy, why) }
            }
            if let picture = call.picture {
                SectionTitle(.callPicture)
                Card(inset: 0) {
                    if let image = UIImage(contentsOfFile: picture.path) {
                        Image(uiImage: image).resizable().scaledToFit().accessibilityLabel(Text(.callPicture))
                        ShareLink(item: picture) { Row("square.and.arrow.up", .callPictureShare) }.buttonStyle(.row)
                    } else {
                        Text(.callPictureGone).type(.body).foregroundStyle(.ink2).padding(.horizontal, 16).padding(.vertical, 18)
                    }
                }
            }
            SectionTitle(tool)
            code(call.sent)
            SectionTitle(Text(call.isFailed ? .callReturnedError : .callReturned), color: call.isFailed ? .fail : .ink3)
            code(call.answer)
        }
        .pageTitle(call.title)
    }

    static func seconds(_ seconds: Double) -> String { seconds.formatted(.number.precision(.fractionLength(1))) }

    /// "The AI called phone_touch", with the name of the tool as a machine writes it.
    private var tool: Text {
        var text = AttributedString(localized: .callSent(tool: call.tool))
        if let range = text.range(of: call.tool) { text[range].font = .custom("GeistMono-Medium", fixedSize: 13) }
        return Text(text)
    }

    private func fact(_ name: LocalizedStringResource, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 20) {
            Text(name).type(.body).foregroundStyle(.ink)
            Text(value).type(.body).foregroundStyle(.ink2).multilineTextAlignment(.trailing).frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 16).padding(.vertical, 13).frame(minHeight: 54)
        .accessibilityElement(children: .combine)
    }

    private func code(_ text: String) -> some View {
        Card { Text(text.isEmpty ? "–" : text).type(.code).foregroundStyle(.ink).textSelection(.enabled).padding(.horizontal, 16).padding(.vertical, 14) }
    }
}
