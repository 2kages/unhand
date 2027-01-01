import SwiftUI

struct SettingsView: View {
    let model: AppModel
    let open: (Route) -> Void
    let pairAgain: () -> Void
    @State private var isKeepOpen = Demo.shows("set-keep")
    @State private var isLanguageOpen = Demo.shows("set-lang")
    @State private var isLookOpen = Demo.shows("set-look")
    @State private var isUnlockOpen = ["set-unlock", "set-unlock-wrong", "set-unlock-on", "set-unlock-stopped", "set-unlock-help"].contains(where: Demo.shows)
    @State private var isSettingUp = false

    var body: some View {
        Page {
            LargeTitle(.settingsTitle)
            SectionTitle(.settingsGeneral)
            Card {
                Button { isLanguageOpen = true } label: { Row("globe", .settingsLanguage, value: Language.now.name, end: .choice) }
                Button { isLookOpen = true } label: { Row("circle.lefthalf.filled", .lookTitle, value: say(Look.now.name), end: .choice) }
                Button { isKeepOpen = true } label: { Row("photo", .picsTitle, value: say(model.keep.name), end: .choice) }
            }
            SectionTitle(.setPhone)
            Card {
                Button(action: pairAgain) { Row("iphone.and.arrow.forward", .settingsPairAgain, end: .screen) }
                Button { isUnlockOpen = true } label: { Row("lock.open", .setUnlock, value: say(unlocking), end: .choice) }
                Button { isSettingUp = true } label: { Row("list.bullet.rectangle", .settingsSetupIos, end: .screen) }
            }
            SectionTitle(.settingsAbout)
            Card {
                Button { open(.privacy) } label: { Row("hand.raised", .settingsPrivacy, end: .screen) }
                Button { open(.licences) } label: { Row("doc.text", .settingsLicences, end: .screen) }
            }
            Text("\(Text(.settingsVersion)) \(version)").type(.detail).foregroundStyle(.ink3).frame(maxWidth: .infinity).padding(.top, 12)
                // For whoever looks into a start that failed: nobody else gets to see it.
                .contextMenu {
                    if !model.tries.isEmpty {
                        Button { UIPasteboard.general.string = model.tries.joined(separator: "\n") } label: { Text(.commonCopy) }
                    }
                }
        }
        .buttonStyle(.row)
        .sheet(isPresented: $isKeepOpen) { KeepSheet(model: model) }
        .sheet(isPresented: $isLanguageOpen) { LanguageSheet() }
        .sheet(isPresented: $isLookOpen) {
            SheetPage(.lookTitle) { Choices(all: Look.allCases, now: .now, name: { say($0.name) }, choose: Look.choose) }
        }
        .sheet(isPresented: $isUnlockOpen) { UnlockSheet(model: model) }
        .fullScreenCover(isPresented: $isSettingUp) { SetupView(model: model, isGuide: true) }
    }

    private var unlocking: LocalizedStringResource {
        switch model.unlocking {
        case .off: .setUnlockOff
        case .on: .setUnlockOn
        case .stopped: .setUnlockStopped
        }
    }

    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }
}

/// Each language in its own words. The app changes at once.
struct LanguageSheet: View {
    var body: some View {
        SheetPage(.settingsLanguage) {
            Choices(all: Language.allCases, now: .now, name: \.name, choose: Language.choose)
            Text(.langNote).type(.detail).foregroundStyle(.ink2)
        }
    }
}
