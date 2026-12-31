import SwiftUI

/// Starts ChatGPT Voice, and says how to start it without this app.
struct TalkView: View {
    let model: AppModel
    @State private var isStarting = false
    @State private var isManualOpen = Demo.shows("talk-manual")
    /// Why it didn't start.
    @State private var why: String?
    @Environment(\.openURL) private var openURL

    var body: some View {
        Page {
            Intro(title: say(.voiceTitle), text: say(.voiceBody))
            if let why { Note(problem: explain(why)) }
            Button {
                Task {
                    isStarting = true
                    defer { isStarting = false }
                    if await model.talkFromApp() { openURL(Talk.voice) }
                    why = model.problem
                }
            } label: { Label { Text(.homeTalk) } icon: { Image(systemName: "waveform") } }
                .buttonStyle(.primary(isBusy: isStarting)).disabled(isStarting)
            SectionTitle(.talkWays)
            Card {
                Row(icon: "person.wave.2", title: say(.voiceSiriSay), isStrong: true, detail: say(.voiceSiriBody), end: .chosen) {}
                Row(icon: "iphone.radiowaves.left.and.right", title: say(.voiceBack), isStrong: true, detail: "\(say(.voiceBackBody)). \(say(.voiceBackCost)).") {
                    Button { isManualOpen = true } label: { Text(.manualGo) }.buttonStyle(.small).padding(.top, 10)
                }
            }
            Disclosure(title: .vocalTitle) { Text(verbatim: "\(say(.voiceVocalBody)). \(say(.voiceVocalCost)). \(say(.voiceShortcutBody))") }
            Disclosure(title: .talkHelp) { Text("\(Text(.talkHelpBody)) \(Text(.voiceIdle))") }
        }
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isManualOpen) {
            SheetPage(.manualTitle) {
                NumberedLines(lines: [.manual1, .manual2, .manual3], style: .bodyMedium).padding(.vertical, 6)
                Button { openURL(URL(string: "shortcuts://")!) } label: { Text(.voiceShortcutOpen) }.buttonStyle(.primary)
            }
        }
    }
}
