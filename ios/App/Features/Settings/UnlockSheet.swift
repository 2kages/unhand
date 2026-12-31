import SwiftUI

/// The passcode with which AIs may open the locked phone. It is never shown again, only replaced or deleted.
struct UnlockSheet: View {
    let model: AppModel
    @State private var passcode = Demo.shows("set-unlock-wrong") ? "abcd" : ""
    @State private var isRefused = Demo.shows("set-unlock-wrong")
    /// No AI sees this page. iOS shows the last digit for a moment, so nobody types before.
    @State private var isHidden = false
    @State private var isHelpOpen = Demo.shows("set-unlock-help")
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let state = model.unlocking
        SheetPage {
            HStack(spacing: 12) {
                Text(.setUnlock).type(.title).foregroundStyle(.ink).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button { isHelpOpen = true } label: {
                    Image(systemName: "questionmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(.ink)
                        .frame(width: 34, height: 34).background(.raised, in: .circle).padding(5).contentShape(.circle)
                }
                .buttonStyle(.plain).padding(-5)
            }
            if state != .on {
                Note(kind: state == .stopped ? .fail : .neutral, icon: state == .stopped ? "exclamationmark.circle" : "lock", text: say(state == .stopped ? .unlockStopped : .unlockRisk)) {}
                SecureField(text: $passcode) { Text(.unlockField).foregroundStyle(.ink3) }
                    .keyboardType(.numberPad).type(.body).foregroundStyle(.ink)
                    .padding(.horizontal, 16).frame(minHeight: 52).background(.raised, in: .rect(cornerRadius: Layout.inner))
                    .disabled(!isHidden)
                    .task(holdBack)
            }
            if isRefused { Text(.unlockDigits).type(.detail).foregroundStyle(.fail) } else if state != .stopped {
                Text(.unlockBody).type(.detail).foregroundStyle(.ink2)
            }
            if state != .on { Button(action: save) { Text(.unlockSave) }.buttonStyle(.primary).disabled(passcode.count < 4) }
            if state != .off { Button { set(nil) } label: { Text(.unlockRemove) }.buttonStyle(.plainBad) }
        }
        .onChange(of: passcode) { isRefused = false }
        .sheet(isPresented: $isHelpOpen) { UnlockHelp() }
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

/// What only some people ask, one answer at a time.
private struct UnlockHelp: View {
    @State private var open: Int? = 0

    var body: some View {
        let all: [(LocalizedStringResource, LocalizedStringResource)] = [
            (.unlockHelpWhere, .unlockHelpWhereBody), (.unlockHelpWho, .unlockHelpWhoBody), (.unlockHelpWrong, .unlockHelpWrongBody),
        ]
        SheetPage {
            ForEach(all.indices, id: \.self) { index in
                Disclosure(title: all[index].0, shared: Binding { open == index } set: { open = $0 ? index : nil }) { Text(all[index].1) }
            }
        }
    }
}
