# PhoneConnector cho iPhone

App cho ChatGPT, Claude hoặc Gemini đọc màn hình và bấm thay bạn trên chính chiếc iPhone cài nó, không cần máy tính. Cần iOS 27.

```
ChatGPT / Claude / Gemini
   │  https://phoneconnector.kiennt.com/mcp/<mã của máy>
relay (../relay, Cloudflare)          chỉ chuyển lệnh, không lưu gì
   │  WebSocket do iPhone tự gọi ra, nên chạy được bằng 4G
Tunnel (VPN trong app)                lõi Rust `core/` nằm ở đây vì iOS không dừng VPN khi app ẩn; đóng app thì nó tự tắt
   │  10.7.0.1: gói tin quay về chính iPhone
phần điều khiển của Apple             thứ Xcode vẫn dùng: đọc màn hình, chạm, gõ, mở app
```

## Dùng
Cài bằng TestFlight: <https://testflight.apple.com/join/jqrFyWqC>

1. Mở app, bấm **Ghép đôi** (cần Wi-Fi). Trong Settings, gõ "Developer Mode" vào ô tìm kiếm, mở trang đó, bấm **Pair with PhoneConnector** ở cuối trang và nhập mật mã. Làm một lần. Công tắc ở trang đó đang tắt thì bật lên: iPhone khởi động lại, rồi bấm Ghép đôi lại từ đầu.
2. Quay lại app, cho phép thêm VPN. Lần đầu app tải gói điều khiển của Apple, khoảng 20 MB.
3. Chép **địa chỉ MCP** rồi thêm vào AI: trang "Cách thêm vào ChatGPT, Claude, Gemini" trong app chỉ từng bước.

Hai công tắc trên màn hình chính:
- **Cho phép điều khiển iPhone**: tắt thì VPN dừng, không AI nào đọc hay bấm được gì.
- **Bật MCP**: tắt thì AI không gọi vào được, nhưng phần điều khiển vẫn mở, nên bật lại là dùng ngay, kể cả khi đang dùng 4G.

Tắt cái nào thì ChatGPT vẫn giữ kết nối với địa chỉ (relay tự trả lời) và được báo là bạn đang tắt. Bật lại là dùng tiếp, không phải thêm lại plugin.

**Đóng app là tắt hết**: vuốt đóng app thì VPN, phần đọc màn hình và phần bấm tắt theo, mở lại app mới bật. Sang app khác thì vẫn chạy.

**Gọi AI bằng giọng nói** (lệnh "Nói chuyện với AI"): app tự bật hai công tắc đó, kể cả khi đang đóng, iOS mở thẳng ChatGPT Voice, app gõ và gửi giúp chữ "alo" để ChatGPT lên tiếng ngay, rồi máy về màn hình chính. Nghe nó trả lời là bạn nói được: nó nghe ở nền và điều khiển máy. Các cách gọi:
- Siri: "Siri, AI" (tiếng Anh thêm "Start AI", "Talk to AI"; tiếng Việt thêm "Bật AI", "Nói chuyện với AI"). Muốn gọi "Siri" thay cho "Hey Siri": Cài đặt › Siri › Requests.
- Câu gọi riêng không qua Siri (Trợ năng › Vocal Shortcuts), hoặc gõ 2 lần vào lưng máy (Trợ năng › Touch › Back Tap): hai chỗ này chỉ nhận phím tắt, nên tạo trước một phím tắt trong app Phím tắt, thêm hành động "Nói chuyện với AI" của PhoneConnector. Cả hai đều của iOS và chạy cả khi PhoneConnector đã đóng: Vocal Shortcuts giữ micro mở suốt (chấm cam, tên "Accessibility Controls"), Back Tap đọc cảm biến chuyển động suốt lúc màn hình sáng. Đo trên iPhone 14 Plus: tiến trình của hai phần này tốn 10–13 % CPU, chưa kể phần micro, nên máy nóng. Siri thì không tốn thêm.
- Gọi bằng ba cách trên mà không mở app thì sau 15 phút không có lệnh nào, mọi thứ tự tắt.

Cần có: app ChatGPT đăng nhập đúng tài khoản có plugin này, quyền của plugin là **Allow all tools** (đang nói chuyện thì không bấm đồng ý từng bước được), iPhone đang mở khoá.

**Kiểm tra**: app gọi vào địa chỉ của chính nó như một AI, nhờ bấm một ô trên trang, rồi cho biết chặng nào hỏng.

Ai có địa chỉ cũng dùng được iPhone khi công tắc đang bật. Menu "…": **Đổi địa chỉ** (địa chỉ cũ ngừng ngay), **Ghép đôi lại**.

## Công cụ
| Công cụ | Việc |
|---|---|
| `phone_read`, `phone_screenshot` | đọc chữ và nút trên màn hình; chụp ảnh |
| `phone_wait` | chờ một chữ hiện ra, mất đi, hoặc màn hình đổi (tối đa 40 giây) |
| `phone_apps`, `phone_open`, `phone_close` | danh sách app, mở app hoặc trang web, tắt app |
| `phone_touch` | chạm, chạm hai lần, giữ, vuốt, kéo, cuộn, phóng to, thu nhỏ |
| `phone_button` | quay lại, màn hình chính, các app đang mở, thông báo, trung tâm điều khiển, âm lượng, khoá máy |
| `phone_type` | gõ chữ (thay hoặc viết thêm), kèm Enter; không gõ vào ô mật khẩu |
| `phone_clipboard` | đọc, chép bộ nhớ tạm |

Tên và tham số nằm ở `../relay/src/tools.js`, phần làm việc ở `core/src/tools.rs`.

## Lịch sử
Mỗi cuộc trò chuyện là một thư mục, chỉ nằm trên iPhone: `calls.jsonl` có một dòng cho mỗi lần gọi (lúc nào, công cụ, tham số, để làm gì, kết quả, lỗi, mất bao lâu) và các ảnh đã chụp. Xem, chia sẻ, xoá trong app: vuốt ngang một dòng để xoá nó, **Xoá hết** ở trang xem tất cả thì hỏi lại trước.
- ChatGPT gửi mã của từng cuộc trò chuyện (`openai/session`), nên chat lại hôm sau vẫn vào đúng phiên cũ.
- Claude, Gemini không gửi mã đó: phiên tính theo kết nối, nghỉ quá 30 phút thì tính là phiên mới.
- Ảnh giữ tối đa 500 MB, ảnh cũ xoá trước. Chữ giữ tới khi bạn xoá.

## Giới hạn
- iPhone phải đang mở khoá. iOS chỉ chạy một VPN mỗi lúc.
- Khởi động lại iPhone thì mở app một lần, vì VPN chỉ chạy cùng app. Không phải ghép đôi lại: ghép đôi chỉ mất khi xoá tên PhoneConnector ở trang Developer Mode trong Settings.
- iOS chỉ mở phần điều khiển khi có Wi-Fi hoặc đang ở Chế độ máy bay. Mở được rồi thì chuyển sang 4G vẫn chạy tiếp, cho tới khi đóng app. Vì vậy ra đường dùng 4G thì đừng vuốt đóng app; lỡ đóng thì mở app, bật Chế độ máy bay tới khi app báo mở được rồi tắt.
- iOS có thể tự dọn app đang ẩn để lấy bộ nhớ. Khi đó phần điều khiển vẫn chạy, và tự tắt sau 15 phút không có lệnh nào.
- Lên App Store thì khó được duyệt: app dùng phần điều khiển dành cho lập trình viên, và Apple chỉ nhận app VPN từ tài khoản công ty, còn 3kages là tài khoản cá nhân.

## Sửa code
- `./build.sh` tạo app, đưa lên TestFlight cho nhóm "Nội bộ" rồi báo Apple nhận hay từ chối, khoảng 5 phút, và **không chạm vào iPhone nào**: Xcode có thói quen tự dò các iPhone đã ghép với Mac, nên nó chạy trong `cage.sb`, nơi không gọi ra máy nào được.
- `node ship.mjs open` đưa bản mới nhất cho cả nhóm "Open beta" (link công khai). Mỗi số phiên bản mới (`MARKETING_VERSION`) phải chờ Apple duyệt trước.
- `node ship.mjs state` xem Apple duyệt tới đâu: `WAITING_FOR_BETA_REVIEW` là đang chờ, `IN_BETA_TESTING` là mọi người cài được, `BETA_REJECTED` là bị từ chối.
- App nằm trong tài khoản Apple 3kages (team 48S48JJ8SW), mã app `com.twokages.phoneconnector`. Máy này không giữ chìa khoá nào: `ship.mjs` làm mọi việc trên Mac của Toàn ("Personal - Home") qua Paseo. Xcode ở đó đang đăng nhập 3kages nên tự ký và tải lên. Đừng để Xcode trên máy này tự ký: nó để chìa khoá và hồ sơ ở chỗ chương trình khác trên Mac tìm thấy và dùng để cài app của chúng lên iPhone.
- Đổi tài khoản Apple: đổi `APP_ID` trong `project.yml`; `teamID`, `APP`, `OPEN_BETA` và tên máy trong `ship.mjs`; tạo hai mã app (có Network Extensions, App Groups) trên developer.apple.com và một app trên App Store Connect. Phải là tài khoản trả phí vì app có VPN.
- Từ tháng 4/2027 Apple chỉ nhận app tạo bằng Xcode 27 trở lên.
- Lệnh Siri: `App/Talk.swift`; câu nói ở `App/*.lproj/AppShortcuts.strings`, tên gọi khác của app ở `INAlternativeAppNames` trong `project.yml`. Phần chào ChatGPT rồi đưa nó về nền chạy trong lõi (`talk`, `greet` trong `core/src/tools.rs`), vì iOS dừng app ngay khi lệnh xong. Phải gõ và bấm gửi vì link mở Voice bỏ qua chữ kèm theo; gõ bằng phím vì dán thì iOS hỏi lại, mất 5–8 giây. Đo trên iPhone thật: chữ gõ trước khi bàn phím hiện ra thì mất; mở link đó khi cuộc gọi còn bật thì ChatGPT tắt cuộc gọi, nên 4 giây chưa vào Voice là lõi bấm "Switch to Voice".
- Đóng app thì tắt hết: app đang ngủ bị iOS tắt mà không được báo, nên tunnel tự theo dõi tiến trình của app (`follow` trong `Tunnel/PacketTunnelProvider.swift`). Đừng bật on-demand cho VPN: tunnel vừa tắt là iOS bật lại ngay.
- Máy nóng (12/2026): trình đọc màn hình của iOS (`axauditd`) mà bị bỏ ngang thì nó cứ đọc lại cả màn hình sau mỗi thay đổi, dù không còn ai nối vào. Vì vậy lõi chỉ mở nó khi có lệnh và luôn bảo nó dừng khi xong (`unread` trong `core/src/phone.rs`). Bản thân VPN chỉ tốn 0,03 % CPU.
- `cd core && cargo test`. `phonectl` (`cargo run --features usb --bin phonectl`) là lõi chạy trên Mac với iPhone có mã đặt trong `PHONE_UDID`; không đặt thì nó không chạm vào máy nào.
- `../relay/test.mjs` thử relay bằng điện thoại giả, `../relay/deploy.sh` đưa lên rồi thử lại.

Nguồn mã và giấy phép: `NOTICE.md`.
