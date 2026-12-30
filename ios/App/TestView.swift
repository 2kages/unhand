import SwiftUI

/// Whether an AI can operate this iPhone. The app does what an AI does: it calls its own address, and has a button on this
/// page pressed.
struct TestView: View {
    let model: Model
    private static let target = "Ô để AI bấm thử"
    @State private var round = 0
    @State private var isRunning = true
    @State private var isPressed = false
    /// Why the call failed.
    @State private var why: String?

    var body: some View {
        List {
            Section {
                Button { isPressed = true } label: {
                    // The words stay until the end: the AI looks for them, and the owner may press this as well.
                    Label(isPressed && !isRunning && why == nil ? "AI bấm được rồi" : Self.target, systemImage: isPressed ? "checkmark.circle.fill" : "hand.tap")
                        .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 24)
                }
                .foregroundStyle(isPressed ? .green : .accentColor)
            } footer: {
                Text("App gọi vào địa chỉ MCP của chính nó, giống như ChatGPT sẽ gọi, rồi bấm ô này thay bạn.")
            }
            Section {
                step("VPN", model.status == nil ? model.problem ?? "VPN chưa trả lời." : "ready")
                step("Máy chủ trung gian", model.status?.relay)
                step("Phần điều khiển của iPhone", model.status?.phone)
                step("Đọc màn hình và bấm", why ?? (isPressed ? "ready" : "Đã bấm nhưng không trúng ô ở trên."))
            }
            Section { Button("Thử lại") { round += 1 }.disabled(isRunning) }
        }
        .navigationTitle("Kiểm tra")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: round) {
            (isRunning, isPressed, why) = (true, false, nil)
            await model.retry()
            try? await Task.sleep(for: .seconds(1)) // for the page to come to rest
            for _ in 0..<40 where model.isStarting { try? await Task.sleep(for: .milliseconds(250)) }
            why = await model.press(Self.target)
            // With one of the others broken this one can't work, and says nothing new.
            if model.status?.relay != "ready" || model.status?.phone != "ready", why != nil { why = "Các chặng trên phải chạy trước." }
            isRunning = false
        }
    }

    /// `word`: "ready", or why not. Nil: can't be known.
    private func step(_ title: String, _ word: String?) -> some View {
        let isGood = word == "ready"
        return StateRow(mark: isGood ? .good : isRunning ? .busy : word == nil ? .unknown : .bad, title: title,
                        detail: isGood || isRunning ? nil : word.map(Words.explain))
    }
}
