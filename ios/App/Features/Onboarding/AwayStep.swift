import SwiftUI

/// After the end, for who wants it: the shortcut that reconnects on mobile data. Shortcuts doesn't come back by itself, and iOS doesn't
/// say whether the shortcut was added. So once its page was opened, this one only offers to finish.
struct AwayStep: View {
    let model: AppModel
    let flow: SetupFlow

    var body: some View {
        let isBack = model.shortcut != .missing
        StagePage(title: .obAwayTitle, text: isBack ? .obAwayBack : .obAwayBody) {
            Bridge(from: "wifi", to: "cellularbars", holds: true)
        } dock: {
            if isBack {
                Button { flow.next() } label: { Text(.commonDone) }.buttonStyle(.primary)
                Button(action: model.addShortcut) { Text(.reconnectAdd) }.buttonStyle(.plainInk)
            } else {
                Button(action: model.addShortcut) { Text(.reconnectAdd) }.buttonStyle(.primary)
                    .help([.init(.obAwayHelp, .obAwayHelpBody), .init(.obAwayLater, .obAwayLaterBody)])
            }
        }
        // Everything else is done, so "Later" leaves nothing open.
        .stepBar(flow, isDone: true, later: isBack ? nil : flow.next)
    }
}
