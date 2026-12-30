import SwiftUI

/// The AIs. They are not equals, and the tag at the end of each row says so. Without `pick` it is there to read.
struct AssistantList: View {
    var pick: ((Assistant) -> Void)?
    var seePrivacy: (() -> Void)?

    var body: some View {
        Card(inset: 16) {
            ForEach(Assistant.allCases, id: \.self) { assistant in
                if let pick { Button { pick(assistant) } label: { row(assistant) } } else { row(assistant) }
            }
        }
        .buttonStyle(.row)
        if let seePrivacy {
            Button(action: seePrivacy) {
                Text("\(Text(.obConnectSees)) \(Text(.settingsPrivacy).underline())").type(.detail).foregroundStyle(.ink3).multilineTextAlignment(.leading)
                    .padding(.horizontal, 16).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(.rect)
            }
            .buttonStyle(.plain)
        } else {
            Footer(.obConnectSees)
        }
    }

    private func row(_ assistant: Assistant) -> some View {
        HStack(spacing: 14) {
            Text(assistant.name).type(.bodyMedium).foregroundStyle(.ink).lineLimit(1).layoutPriority(1)
            Text(assistant.tag).type(.body).foregroundStyle(.ink3).lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .trailing)
            if pick != nil { Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(.ink3).accessibilityHidden(true) }
        }
        .padding(.horizontal, 16).frame(minHeight: 60).contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// "Add to your AI" on Home: the list, and then a page for one of them.
struct GuideView: View {
    let pick: (Assistant) -> Void
    let seePrivacy: () -> Void
    var body: some View { Page { AssistantList(pick: pick, seePrivacy: seePrivacy) }.pageTitle(.guideTitle) }
}
