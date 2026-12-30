import SwiftUI

/// This phone, the two switches and the AI, on the line that joins them.
struct LineCard: View {
    let model: AppModel
    let pairAgain: () -> Void

    var body: some View {
        let (control, mcp) = (model.control, model.mcp)
        let first: Stretch = control.mark == .live ? .live : .cut
        let second: Stretch = control.mark == .live && mcp.mark == .live ? .live : .cut
        VStack(spacing: 0) {
            LinePart(above: .none, below: first, order: 0) { end("iphone") } content: { name(.homeNodePhoneIos) }
            LinePart(above: first, below: second, order: 1) { Node(mark: control.mark) } content: {
                SwitchPart(name: .homeControl, isOn: Binding { model.step != .paused } set: { model.setPaused(!$0) }, condition: control) {
                    switch control.fix {
                    case .retry: Button { Task { await model.retry() } } label: { Text(.commonRetry) }
                    case .pairAgain: Button(action: pairAgain) { Text(.settingsPairAgain) }
                    case nil: EmptyView()
                    }
                }
            }
            LinePart(above: second, below: second, order: 2) { Node(mark: mcp.mark, touches: model.status?.calls ?? 0) } content: {
                SwitchPart(name: .homeMcp, isOn: Binding { model.isOpen } set: { model.setOpen($0) }, condition: mcp) {}
            }
            LinePart(above: second, below: .none, order: 3) { end("bubble.left.and.text.bubble.right") } content: {
                VStack(alignment: .leading, spacing: 6) {
                    name(.homeNodeAi)
                    AddressView(address: model.secrets.address)
                }
            }
        }
        // A row of a list is measured late when a state gets longer. The text keeps its height until then.
        .fixedSize(horizontal: false, vertical: true)
        .padding(EdgeInsets(top: 4, leading: 16, bottom: 18, trailing: 16))
        .modifier(CardSurface())
    }

    private func end(_ icon: String) -> some View {
        Image(systemName: icon).font(.system(size: 17, weight: .medium)).foregroundStyle(.ink).frame(width: 24, height: 24).accessibilityHidden(true)
    }

    private func name(_ text: LocalizedStringResource) -> some View {
        Text(text).type(.detailMedium).foregroundStyle(.ink2).frame(height: 24)
    }
}

private struct SwitchPart<Fix: View>: View {
    let name: LocalizedStringResource
    @Binding var isOn: Bool
    let condition: Condition
    @ViewBuilder let fix: Fix

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Toggle(isOn: $isOn) {
                Text(name).type(.headline).foregroundStyle(.ink)
                    .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                    .contentShape(.rect)
                    .onTapGesture { isOn.toggle() }
            }
            .tint(.liveFill)
            .padding(.vertical, -2)
            VStack(alignment: .leading, spacing: 2) {
                Text(condition.title).type(.bodyMedium).foregroundStyle(condition.mark.color)
                if let detail = condition.detail { Text(detail).type(.detail).foregroundStyle(.ink2) }
            }
            .accessibilityElement(children: .combine)
            if condition.fix != nil { fix.buttonStyle(.small).padding(.top, 8) }
        }
    }
}
