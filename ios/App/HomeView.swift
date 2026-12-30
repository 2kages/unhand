import SwiftUI
import UniformTypeIdentifiers

struct HomeView: View {
    let model: Model
    @State private var isChangingAddress = false

    var body: some View {
        NavigationStack {
            List {
                switch model.step {
                case .unpaired, .offering, .offered: PairSection(model: model)
                case .on, .paused:
                    ControlSection(model: model)
                    CallsSection(model: model)
                    Section {
                        NavigationLink { TestView(model: model) } label: { Label("Kiểm tra", systemImage: "hand.tap") }
                            .disabled(model.step == .paused || !model.isOpen)
                    }
                    LatestSection(calls: model.status?.calls)
                }
            }
            .navigationTitle("PhoneConnector")
            .toolbar { if model.step == .on || model.step == .paused { menu } }
            .alert("Đổi địa chỉ?", isPresented: $isChangingAddress) {
                Button("Đổi địa chỉ", role: .destructive) { Task { await model.changeAddress() } }
                Button("Huỷ", role: .cancel) {}
            } message: {
                Text("Địa chỉ cũ ngừng dùng được ngay. Bạn cần thêm địa chỉ mới vào từng AI đang dùng.")
            }
        }
    }

    private var menu: some View {
        Menu("Thêm", systemImage: "ellipsis") {
            Button("Đổi địa chỉ", systemImage: "arrow.triangle.2.circlepath") { isChangingAddress = true }
            Button("Ghép đôi lại", systemImage: "iphone.and.arrow.forward") { Task { await model.pair() } }
        }
    }
}

// MARK: pairing

private struct PairSection: View {
    let model: Model
    @Environment(\.openURL) private var openURL

    var body: some View {
        Section {
            line(1, "Bấm Ghép đôi. iPhone hỏi về Mạng cục bộ thì chọn Cho phép.")
            line(2, "Bấm Mở Cài đặt, gõ \(Words.page) vào ô tìm kiếm ở dưới cùng, rồi chọn kết quả đầu tiên. Công tắc ở đó đang tắt thì bật lên: iPhone khởi động lại, rồi làm lại từ bước 1.")
            line(3, "Ở cuối trang đó, bấm dòng có tên PhoneConnector, nhập mật mã, rồi quay lại đây.")
        } header: {
            Text("Ghép đôi iPhone với app này")
        } footer: {
            Text("""
            Làm một lần. Không thấy \(Words.page) trong Cài đặt thì để app này chờ khoảng 10 giây, đóng hẳn Cài đặt rồi mở lại.

            Sau đó ChatGPT, Claude hoặc Gemini, tuỳ bạn chọn, đọc được màn hình và bấm thay bạn. Khi AI dùng máy, nội dung màn hình đi qua phoneconnector.kiennt.com tới AI đó. Máy chủ này chỉ chuyển tiếp, không lưu lại.
            """)
        }
        if #unavailable(iOS 27) {
            Text("Cần iOS 27 trở lên. Máy này đang dùng iOS \(UIDevice.current.systemVersion).")
        } else if model.step == .unpaired {
            Section {
                wide("Ghép đôi") { Task { await model.pair() } }
            } footer: {
                if let problem = model.problem { Text(Words.explain(problem)).foregroundStyle(.red) }
            }
        } else {
            HStack(spacing: 12) {
                ProgressView()
                Text(model.step == .offered ? "Đang chờ bạn chọn PhoneConnector trong Cài đặt" : "Đang chuẩn bị")
            }
            Section { wide("Mở Cài đặt") { openURL(URL(string: "App-prefs:")!) }.disabled(model.step != .offered) }
            Section { Button("Huỷ", role: .cancel) { model.cancelPairing() }.frame(maxWidth: .infinity) }
        }
    }

    /// A button as wide as the list, instead of a row of it.
    private func wide(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).frame(maxWidth: .infinity) }
            .buttonStyle(.borderedProminent).controlSize(.large).listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
    }

    private func line(_ number: Int, _ text: String) -> some View {
        Label { Text(text) } icon: { Text(number, format: .number).font(.headline).foregroundStyle(.tint) }
            .accessibilityElement(children: .combine)
    }
}

// MARK: what the phone lets itself be told

private struct ControlSection: View {
    let model: Model

    var body: some View {
        let state = state
        Section {
            Toggle("Cho phép điều khiển iPhone", isOn: Binding { model.step == .on } set: { model.setPaused(!$0) }).font(.headline)
            StateRow(mark: state.mark, title: state.title, detail: state.detail)
            switch state.fix {
            case .again: Button("Thử lại") { Task { await model.retry() } }
            case .pair: Button("Ghép đôi lại") { Task { await model.pair() } }
            case nil: EmptyView()
            }
        }
    }

    private enum Fix { case again, pair }

    private var state: (mark: StateRow.Mark, title: String, detail: String?, fix: Fix?) {
        if model.step == .paused { return (.off, "Đang tắt", "Không đọc hay bấm được gì trên iPhone này.", nil) }
        if let problem = model.problem { return (.bad, "Chưa chạy được", Words.explain(problem), .again) }
        if model.isLoadingImage { return (.busy, "Đang nạp gói điều khiển của Apple", "Khoảng 20 MB, chỉ cần một lần.", nil) }
        guard let status = model.status, !model.isStarting else {
            return (.busy, "Đang bật", model.isAsking ? "iPhone hỏi thêm cấu hình VPN thì chọn Cho phép. VPN này chỉ dẫn điện thoại về chính nó." : nil, nil)
        }
        switch status.phone {
        case "ready" where status.network == "none": return (.good, "Đã mở được phần điều khiển", "Giờ tắt Chế độ máy bay, hoặc nối mạng lại, là dùng được.", nil)
        case "ready": return (.good, "Sẵn sàng", "Sang app khác vẫn chạy. Đóng hẳn app này là tắt hết, kể cả VPN.", nil)
        case "mobile-data": return (.busy, "Cần Wi-Fi một lần", Words.explain(status.phone), nil)
        case "pairing-rejected": return (.bad, "Cần ghép đôi lại", Words.explain(status.phone), .pair)
        default: return (.bad, "Chưa điều khiển được", Words.explain(status.phone), .again)
        }
    }
}

/// One thing, and how it is doing.
struct StateRow: View {
    enum Mark { case good, busy, bad, off, unknown }
    let mark: Mark
    let title: String
    let detail: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            switch mark {
            case .good: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            case .bad: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            case .off: Image(systemName: "pause.circle.fill").foregroundStyle(.secondary)
            case .unknown: Image(systemName: "questionmark.circle.fill").foregroundStyle(.secondary)
            case .busy: Image(systemName: "circle").hidden().overlay { ProgressView() } // on the line of the text, as the others
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                if let detail { Text(detail).font(.subheadline).foregroundStyle(.secondary) }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: who may call in

private struct CallsSection: View {
    let model: Model
    @State private var isCopied = false

    var body: some View {
        let (state, address) = (state, model.secrets.address)
        Section {
            Toggle("Bật MCP", isOn: Binding { model.isOpen } set: { model.setOpen($0) }).font(.headline)
            StateRow(mark: state.mark, title: state.title, detail: state.detail)
            Text(address).font(.callout.monospaced()).lineLimit(1).truncationMode(.middle)
            Button(isCopied ? "Đã sao chép" : "Sao chép", systemImage: isCopied ? "checkmark" : "doc.on.doc") {
                // Whoever has it can use the phone, so it doesn't stay in the clipboard.
                UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: address]], options: [.expirationDate: Date.now + 600])
                isCopied = true
            }
            .task(id: isCopied) {
                try? await Task.sleep(for: .seconds(3))
                isCopied = false
            }
            ShareLink("Gửi sang máy khác của bạn", item: address)
            NavigationLink { GuideView() } label: { Label("Cách thêm vào ChatGPT, Claude, Gemini", systemImage: "questionmark.circle") }
        } footer: {
            Text("Ai có địa chỉ này cũng dùng được iPhone của bạn. Đừng đăng lên đâu hoặc gửi cho người khác.")
        }
    }

    private var state: (mark: StateRow.Mark, title: String, detail: String?) {
        if !model.isOpen { return (.off, "Đang tắt", "AI không gọi vào được. ChatGPT vẫn giữ kết nối với địa chỉ này, bật lại là dùng được ngay, kể cả khi đang dùng 4G.") }
        guard model.step == .on, model.problem == nil else { return (.off, "Đang chờ phần điều khiển iPhone ở trên", nil) }
        guard model.status?.network != "none" else { return (.busy, "Đang chờ có mạng", nil) }
        switch model.status?.relay {
        case "ready": return (.good, "Đang bật", "AI có địa chỉ này gọi vào được, kể cả khi bạn đang ở app khác.")
        case nil, "connecting", "off": return (.busy, "Đang nối máy chủ trung gian", nil)
        case let why?: return (.busy, "Đang nối máy chủ trung gian", why)
        }
    }
}

private struct GuideView: View {
    @State private var guide = Guide.chatGPT

    var body: some View {
        List {
            Section {
                ForEach(Array(guide.steps.enumerated()), id: \.offset) { number, step in
                    Label { Text(step) } icon: { Text(number + 1, format: .number).font(.headline).foregroundStyle(.tint) }
                        .accessibilityElement(children: .combine)
                }
                Link("Mở trang này", destination: guide.page)
            } header: {
                Picker("AI", selection: $guide) { ForEach(Guide.allCases, id: \.self) { Text($0.rawValue) } }
                    .pickerStyle(.segmented).padding(.bottom, 8).textCase(nil)
            } footer: {
                Text(guide.note)
            }
        }
        .navigationTitle("Thêm vào AI")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private enum Guide: String, CaseIterable {
    case chatGPT = "ChatGPT", claude = "Claude", gemini = "Gemini"

    var page: URL {
        switch self {
        case .chatGPT: URL(string: "https://chatgpt.com/plugins")!
        case .claude: URL(string: "https://claude.ai/customize/connectors")!
        case .gemini: URL(string: "https://gemini.google.com/app")!
        }
    }

    /// The names of buttons as the pages show them in English.
    var steps: [String] {
        switch self {
        case .chatGPT: [
            "Mở chatgpt.com/plugins bằng trình duyệt.",
            "Chọn Add, rồi Add custom MCP server.",
            "Đặt tên, dán địa chỉ vào ô Server URL. Authentication chọn No authentication.",
            "Đánh dấu ô I understand, bấm Create as a plugin, rồi Connect.",
        ]
        case .claude: ["Mở claude.ai/customize/connectors bằng trình duyệt.", "Chọn + Add, rồi Add custom connector.", "Dán địa chỉ, bấm Continue. Sign-in method chọn No sign-in, rồi Add."]
        case .gemini: ["Mở gemini.google.com bằng trình duyệt, vào Settings, Connected Apps.", "Ở mục Custom apps, thêm app và dán địa chỉ vào ô MCP server URL.", "Khi chat, gõ @ rồi chọn PhoneConnector."]
        }
    }

    var note: String {
        switch self {
        case .chatGPT: "Muốn điều khiển bằng giọng nói thì vào Settings, Plugins, chọn plugin này, đổi Permission thành Allow all tools. Khi đang nói chuyện, ChatGPT không hỏi được từng bước."
        case .claude: "Trang của Claude chỉ hướng dẫn cho gói Pro và Max. Thêm trên web xong thì app Claude trên điện thoại cũng dùng được."
        case .gemini: "Google mới mở phần này cho tài khoản ở Mỹ, từ 18 tuổi. Thêm trên web xong thì app Gemini trên điện thoại cũng dùng được."
        }
    }
}
