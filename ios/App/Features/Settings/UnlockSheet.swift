import SwiftUI

/// The passcode with which AIs may open the locked phone. It is never shown again, only replaced or deleted.
struct UnlockSheet: View {
    let model: AppModel
    @State private var passcode = Demo.shows("set-unlock-wrong") ? "abcd" : ""
    @State private var isRefused = Demo.shows("set-unlock-wrong")
    /// No AI sees this page. iOS shows the last digit for a moment, so nobody types before.
    @State private var isHidden = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let state = model.unlocking
        SheetPage(.setUnlock) {
            if state == .stopped { Note(kind: .fail, icon: "exclamationmark.circle", text: say(.unlockStopped)) {} } else {
                Text(.unlockBody).type(.body).foregroundStyle(.ink2)
            }
            Note(kind: .wait, icon: "exclamationmark.circle", text: say(.unlockRisk)) {}
            if state != .on { field.task(holdBack) }
            if state != .off { Button { set(nil) } label: { Text(.unlockRemove) }.buttonStyle(.plainBad) }
        }
        .onChange(of: passcode) { isRefused = false }
    }

    @ViewBuilder private var field: some View {
        VStack(alignment: .leading, spacing: 8) {
            SecureField(text: $passcode) { Text(.unlockField).foregroundStyle(.ink3) }
                .keyboardType(.numberPad).type(.body).foregroundStyle(.ink)
                .padding(.horizontal, 16).frame(minHeight: 52).background(.raised, in: .rect(cornerRadius: Layout.inner))
                .disabled(!isHidden)
            if isRefused { Text(.unlockDigits).type(.detail).foregroundStyle(.fail) }
            Button(action: save) { Text(.unlockSave) }.buttonStyle(.primary).disabled(passcode.count < 4).padding(.top, 6)
        }
    }

    /// Said again and again, as it ends by itself should the app go away.
    @Sendable private func holdBack() async {
        while !Task.isCancelled {
            isHidden = await model.holdBack()
            try? await Task.sleep(for: .seconds(1))
        }
    }

    /// Only digits: with letters iOS shows a keyboard, whose keys depend on its language.
    private func save() {
        guard passcode.allSatisfy({ ("0"..."9").contains($0) }) else { return isRefused = true }
        set(passcode)
    }

    private func set(_ new: String?) {
        Task {
            await model.setPasscode(new)
            dismiss()
        }
    }
}
