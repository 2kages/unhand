import SwiftUI

struct SettingsView: View {
    let model: AppModel
    let open: (Route) -> Void
    @State private var isChangingAddress = Demo.shows("settings-address")
    @State private var isPairingAgain = Demo.shows("pair-again")
    @State private var isSettingUp = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        Page {
            SectionTitle(.settingsConnection)
            Card {
                Button { open(.signIns) } label: { Row("person.badge.key", .settingsSignIns, end: .screen) }
                Button { isChangingAddress = true } label: { Row("arrow.triangle.2.circlepath", .settingsChangeAddress) }
                Button { isPairingAgain = true } label: { Row("iphone.and.arrow.forward", .settingsPairAgain, end: .screen) }
                Button { isSettingUp = true } label: { Row("list.bullet.rectangle", .settingsSetup, end: .screen) }
            }
            SectionTitle(.settingsGeneral)
            Card {
                Button { open(.voice) } label: { Row("waveform", .settingsVoice, end: .screen) }
                Button { openURL(URL(string: UIApplication.openSettingsURLString)!) } label: {
                    Row("globe", .settingsLanguage, value: String(localized: .settingsLanguageValue), end: .web)
                }
            }
            SectionTitle(.settingsAbout)
            Card {
                Button { open(.privacy) } label: { Row("hand.raised", .settingsPrivacy, end: .screen) }
                Button { openURL(URL(string: "https://github.com/kiennt/unhand")!) } label: {
                    Row("chevron.left.forwardslash.chevron.right", .settingsGithub, end: .web)
                }
                Button { open(.licences) } label: { Row("doc.text", .settingsLicences, end: .screen) }
            }
            Text("\(Text(.settingsVersion)) \(version)").type(.detail).foregroundStyle(.ink3).frame(maxWidth: .infinity).padding(.top, 12)
        }
        .buttonStyle(.row)
        .pageTitle(.settingsTitle)
        .alert(Text(.settingsChangeAddressAsk), isPresented: $isChangingAddress) {
            Button(role: .destructive) { Task { await model.changeAddress() } } label: { Text(.settingsChangeAddress) }
            Button(role: .cancel) {} label: { Text(.commonCancel) }
        } message: { Text(.settingsChangeAddressBody) }
        .sensoryFeedback(.warning, trigger: isChangingAddress) { $1 }
        .fullScreenCover(isPresented: $isPairingAgain) { PairAgainView(model: model) }
        .fullScreenCover(isPresented: $isSettingUp) { SetupView(model: model, isGuide: true) }
    }

    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }
}
