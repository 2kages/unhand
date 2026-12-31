import SwiftUI

/// The passcode with which AIs may open the locked phone. It is never shown again, only replaced or deleted.
struct UnlockSheet: View {
    let model: AppModel
    @State private var passcode = ""
    @State private var isRefused = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SheetPage(.setUnlock) {
            if model.unlocking == .stopped { Note(kind: .fail, icon: "exclamationmark.circle", text: say(.unlockStopped)) {} }
            Text(.unlockBody).type(.body).foregroundStyle(.ink2)
            Note(kind: .wait, icon: "exclamationmark.circle", text: say(.unlockRisk)) {}
            VStack(alignment: .leading, spacing: 6) {
                SecureField(text: $passcode) { Text(.unlockField) }
                    .keyboardType(.numberPad)
                    .type(.body).foregroundStyle(.ink)
                    .padding(.horizontal, 14).frame(minHeight: 48).background(.raised, in: .rect(cornerRadius: Layout.inner))
                if isRefused { Text(.unlockDigits).type(.detail).foregroundStyle(.fail) }
            }
            Button(action: save) { Text(.unlockSave) }.buttonStyle(.primary).disabled(passcode.isEmpty)
            if model.secrets.passcode != nil { Button { set(nil) } label: { Text(.unlockRemove) }.buttonStyle(.plainBad) }
        }
        .onChange(of: passcode) { isRefused = false }
    }

    /// Only digits: with letters iOS shows a keyboard, whose keys depend on its language.
    private func save() {
        guard passcode.count >= 4, passcode.allSatisfy({ ("0"..."9").contains($0) }) else { return isRefused = true }
        set(passcode)
    }

    private func set(_ new: String?) {
        passcode = ""
        Task {
            await model.setPasscode(new)
            dismiss()
        }
    }
}
