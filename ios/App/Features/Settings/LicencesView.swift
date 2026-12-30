import SwiftUI

/// Whose work this app contains (NOTICE.md). The texts lie in `licenses`.
enum Licence: String, CaseIterable, Hashable {
    case idevice, iphoneControl = "iphone-control", mobileDive = "Mobile Dive", cellUse = "cell-use", pinky = "Pinky", freefall = "Freefall", geist = "Geist"

    var kind: String {
        switch self {
        case .idevice, .iphoneControl, .freefall: "MIT"
        case .mobileDive, .cellUse, .pinky: "Apache 2.0"
        case .geist: "OFL 1.1"
        }
    }

    private var file: String {
        switch self {
        case .idevice: "idevice-MIT"
        case .iphoneControl: "iphone-control-MIT"
        case .freefall: "Freefall-MIT"
        case .mobileDive, .cellUse, .pinky: "Apache-2.0"
        case .geist: "Geist-OFL"
        }
    }

    /// The licence itself doesn't name them.
    private var owner: String? {
        switch self {
        case .mobileDive: "Copyright 2026 PallavAg"
        case .cellUse: "Copyright 2026 Raynan Wuyep and cell-use contributors"
        case .pinky: "Pinky, by DIYgod"
        default: nil
        }
    }

    var text: String {
        let text = Bundle.main.url(forResource: file, withExtension: "txt", subdirectory: "licenses").flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        return [owner, text].compactMap(\.self).joined(separator: "\n\n")
    }
}

struct LicencesView: View {
    let open: (Route) -> Void

    var body: some View {
        Page {
            Card(inset: 16) {
                ForEach(Licence.allCases, id: \.self) { licence in
                    Button { open(.licence(licence)) } label: { Row(title: licence.rawValue, value: licence.kind, end: .screen) {} }
                }
            }
            .buttonStyle(.row)
        }
        .pageTitle(.settingsLicences)
    }
}

struct LicenceView: View {
    let licence: Licence

    var body: some View {
        Page { Text(verbatim: licence.text).type(.stamp).foregroundStyle(.ink2).textSelection(.enabled) }
            .pageTitle(licence.rawValue)
    }
}
