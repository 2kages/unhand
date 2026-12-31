import SwiftUI

struct SettingsView: View {
    let model: AppModel
    let open: (Route) -> Void
    @State private var isChangingAddress = Demo.shows("settings-address")
    @State private var isPairingAgain = Demo.shows("pair-again")
    @State private var isSettingUp = false
    @State private var isAskingPasscode = false
    @State private var isRefusingPasscode = false
    @State private var passcode = ""
    @Environment(\.openURL) private var openURL

    var body: some View {
        Page {
            SectionTitle(.settingsConnection)
            Card {
                Button { isChangingAddress = true } label: { Row("arrow.triangle.2.circlepath", .settingsChangeAddress) }
                Button { isPairingAgain = true } label: { Row("iphone.and.arrow.forward", .settingsPairAgain, end: .screen) }
                // A trial: its words are not in ../design yet.
                Button { isAskingPasscode = true } label: {
                    Row("lock.open", "Mở khoá cho AI (thử)", detail: "AI có thể dùng iPhone cả khi máy đang khoá. Mật mã chỉ nằm trên iPhone này.",
                        value: ["ready": "Bật", "stopped": "Đã dừng"][model.status?.unlock ?? ""] ?? "Tắt", end: .screen)
                }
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
                Button { openURL(URL(string: "https://github.com/kiennt/phoneconnector")!) } label: {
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
        .alert(Text(verbatim: "Mật mã iPhone"), isPresented: $isAskingPasscode) {
            SecureField(text: $passcode) { Text(verbatim: "Mật mã bằng số") }.keyboardType(.numberPad)
            Button { save(passcode) } label: { Text(verbatim: "Lưu") }
            if model.secrets.passcode != nil { Button(role: .destructive) { save(nil) } label: { Text(verbatim: "Tắt và xoá mật mã") } }
            Button(role: .cancel) { passcode = "" } label: { Text(.commonCancel) }
        } message: { Text(verbatim: "Ai có địa chỉ MCP của bạn cũng mở được máy. Nhập sai một lần là dừng.") }
        .alert(Text(verbatim: "Chưa lưu mật mã này"), isPresented: $isRefusingPasscode) {
            Button { isAskingPasscode = true } label: { Text(verbatim: "Nhập lại") }
            Button(role: .cancel) {} label: { Text(.commonCancel) }
        } message: { Text(verbatim: "Chỉ dùng được mật mã toàn số, từ 4 số trở lên. Mật mã có chữ thì bạn cần tự mở khoá.") }
        .sensoryFeedback(.warning, trigger: isChangingAddress) { $1 }
        .fullScreenCover(isPresented: $isPairingAgain) { PairAgainView(model: model) }
        .fullScreenCover(isPresented: $isSettingUp) { SetupView(model: model, isGuide: true) }
    }

    /// Only digits: with letters iOS shows a keyboard, whose keys depend on its language.
    private func save(_ new: String?) {
        passcode = ""
        if let new, new.count < 4 || !new.allSatisfy({ ("0"..."9").contains($0) }) {
            isRefusingPasscode = true
            return
        }
        Task { await model.setPasscode(new) }
    }

    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }
}
