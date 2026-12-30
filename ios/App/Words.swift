import Foundation

/// What the owner reads.
enum Words {
    /// The page of Settings where to pair, in the language that Settings has on this phone. No link leads to it, and it is
    /// far down in Privacy & Security, but the search of Settings finds it.
    static let page = Locale.preferredLanguages.first?.hasPrefix("vi") == true ? "Chế độ nhà phát triển" : "Developer Mode"

    /// Why something doesn't work, and what to do about it. The words come from the core and from this app.
    static func explain(_ why: String) -> String {
        switch why {
        case "unpaired": "Mở PhoneConnector rồi ghép đôi trước."
        case "stopped": "Chưa ghép đôi xong. Bấm Ghép đôi để làm lại."
        case "no-wifi": "Ghép đôi cần Wi-Fi. Nối Wi-Fi rồi thử lại."
        case "local-network": "iPhone chưa cho PhoneConnector dùng Mạng cục bộ. Mở Cài đặt › Ứng dụng › PhoneConnector, bật Mạng cục bộ rồi thử lại."
        case "vpn-refused": "PhoneConnector cần thêm một cấu hình VPN. Bấm Thử lại rồi chọn Cho phép. VPN này chỉ dẫn điện thoại về chính nó, mạng của các app khác không đi qua đây."
        case "vpn", "tunnel-off": "Chưa bật được VPN. iPhone chỉ chạy một VPN mỗi lúc: nếu đang dùng VPN khác thì tắt nó trước."
        case "pairing-rejected": "iPhone không nhận lần ghép đôi trước nữa."
        case "mobile-data": "Dùng 4G vẫn được, chỉ lúc mới bật là cần Wi-Fi. Nối Wi-Fi rồi quay lại đây là chạy. Đang ở ngoài thì bật Chế độ máy bay, đợi ở đây báo mở được rồi tắt. Không cần ghép đôi lại."
        case "pairing-service-not-found": "iPhone chưa mở phần điều khiển. Bấm Thử lại. Vẫn vậy thì khởi động lại iPhone, không cần ghép đôi lại."
        case "restart-needed": "iPhone còn giữ gói điều khiển cũ. Khởi động lại iPhone rồi mở app này."
        case "download": "Chưa tải được gói điều khiển của Apple. Kiểm tra mạng rồi thử lại."
        default: why
        }
    }
}
