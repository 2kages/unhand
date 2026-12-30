import SwiftUI

struct SettingsView: View {
    let model: AppModel
    let open: (Route) -> Void
    let pairAgain: () -> Void
    @State private var isKeepOpen = Demo.shows("set-keep")
    @State private var isLanguageOpen = Demo.shows("set-lang")
    @State private var isSettingUp = false

    var body: some View {
        Page {
            LargeTitle(.settingsTitle)
            SectionTitle(.historyTitle)
            Card { Button { isKeepOpen = true } label: { Row("photo", .picsTitle, value: say(model.keep.name), end: .choice) } }
            SectionTitle(.setPhone)
            Card {
                Button(action: pairAgain) { Row("iphone.and.arrow.forward", .settingsPairAgain, end: .screen) }
                Button { isSettingUp = true } label: { Row("list.bullet.rectangle", .settingsSetup, end: .screen) }
            }
            SectionTitle(.settingsGeneral)
            Card { Button { isLanguageOpen = true } label: { Row("globe", .settingsLanguage, value: Language.now.name, end: .choice) } }
            SectionTitle(.settingsAbout)
            Card {
                Button { open(.privacy) } label: { Row("hand.raised", .settingsPrivacy, end: .screen) }
                Button { open(.licences) } label: { Row("doc.text", .settingsLicences, end: .screen) }
            }
            Text("\(Text(.settingsVersion)) \(version)").type(.detail).foregroundStyle(.ink3).frame(maxWidth: .infinity).padding(.top, 12)
        }
        .buttonStyle(.row)
        .sheet(isPresented: $isKeepOpen) { KeepSheet(model: model) }
        .sheet(isPresented: $isLanguageOpen) { LanguageSheet() }
        .fullScreenCover(isPresented: $isSettingUp) { SetupView(model: model, isGuide: true) }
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
