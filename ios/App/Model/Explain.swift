import Foundation

/// Why something doesn't work, and what to do about it. `why` comes from the core and from this app.
func explain(_ why: String) -> String {
    let text: LocalizedStringResource? = switch why {
    case "unpaired": .whyUnpaired
    case "stopped": .whyStopped
    case "no-wifi": .whyNoWifi
    case "local-network": .whyLocalNetwork
    case "vpn-refused": .whyVpnRefused
    case "vpn", "tunnel-off": .whyVpn
    case "pairing-rejected": .whyPairingRejected
    case "mobile-data": .whyMobileData
    case "pairing-service-not-found": .whyPairingServiceNotFound
    case "restart-needed": .whyRestartNeeded
    case "download": .whyDownload
    default: nil
    }
    return text.map { String(localized: $0) } ?? why
}

/// The page of Settings where to pair, in the language that Settings has on this phone, which may not be this app's. No link
/// leads to it, and it is far down in Privacy & Security, but the search of Settings finds it.
let developerModePage: String = {
    let phone = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["AppleLanguages"] as? [String]
    let languages = Demo.isOn ? Locale.preferredLanguages : phone ?? Locale.preferredLanguages
    return languages.first?.hasPrefix("vi") == true ? "Chế độ nhà phát triển" : "Developer Mode"
}()
