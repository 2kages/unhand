import SwiftUI

/// What the phone needs for it.
struct CheckStep: View {
    let model: AppModel
    let flow: SetupFlow
    @State private var isOnWifi: Bool?

    var body: some View {
        let version = Demo.version ?? UIDevice.current.systemVersion, canPair = model.services.canPair
        StepPage(flow: flow, back: .about) {
            Intro(title: .obNeedsTitle, text: .obNeedsBody)
            Card(inset: 54) {
                need(.obNeedsIos, canPair ? .obNeedsIosOk(version: version) : .obNeedsIosBad(version: version)) { Node(mark: canPair ? .passed : .fail) }
                need(.obNeedsWifi, isOnWifi == false ? .obNeedsWifiBad : .obNeedsWifiOk) { Node(mark: isOnWifi.map { $0 ? .passed : .wait } ?? .busy) }
                need(.obNeedsDev, .obNeedsDevBody) { icon("hammer") }
                need(.obNeedsVpn, .obNeedsVpnBody) { icon("network") }
                need(.obNeedsAi, .obNeedsAiBody) { icon("bubble.left.and.text.bubble.right") }
            }
        } dock: {
            Button { flow.next() } label: { Text(.commonContinue) }.buttonStyle(.primary).disabled(!canPair || isOnWifi != true)
        }
        .task { for await isOn in model.services.wifi() { isOnWifi = isOn } }
    }

    private func need(_ title: LocalizedStringResource, _ text: LocalizedStringResource, @ViewBuilder mark: () -> some View) -> some View {
        HStack(alignment: .top, spacing: 14) {
            mark()
            VStack(alignment: .leading, spacing: 0) {
                Text(title).type(.bodyMedium).foregroundStyle(.ink)
                Text(text).type(.detail).foregroundStyle(.ink2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16).padding(.vertical, 13)
        .accessibilityElement(children: .combine)
    }

    private func icon(_ name: String) -> some View { Image(systemName: name).font(.system(size: 17, weight: .medium)).foregroundStyle(.ink).frame(width: 24, height: 24) }
}
