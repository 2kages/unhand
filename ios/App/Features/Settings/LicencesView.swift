import SwiftUI

/// Whose work this app contains (NOTICE.md). The texts lie in `licenses`.
enum Licence: String, CaseIterable, Hashable {
    case idevice, iphoneControl = "iphone-control", mobileDive = "Mobile Dive", cellUse = "cell-use", pinky = "Pinky", freefall = "Freefall", geist = "Geist", crates = "Rust crates"

    var kind: String? {
        switch self {
        case .idevice, .iphoneControl, .freefall: "MIT"
        case .mobileDive, .cellUse, .pinky: "Apache 2.0"
        case .geist: "OFL 1.1"
        case .crates: nil // many
        }
    }

    /// Resources in `licenses`.
    private var files: [String] {
        switch self {
        case .idevice: ["idevice-MIT"]
        case .iphoneControl: ["iphone-control-MIT"]
        case .freefall: ["Freefall-MIT"]
        case .mobileDive: ["Mobile-Dive-NOTICE", "Apache-2.0"]
        case .cellUse, .pinky: ["Apache-2.0"]
        case .geist: ["Geist-OFL"]
        case .crates: ["Rust-crates"] // scripts/rust-licences.py
        }
    }

    /// The licence itself doesn't name them.
    private var owner: String? {
        switch self {
        case .cellUse: "Copyright 2026 Raynan Wuyep and cell-use contributors"
        case .pinky: "Pinky, by DIYgod"
        default: nil
        }
    }

    var text: String {
        let texts = files.map { Bundle.main.url(forResource: $0, withExtension: "txt", subdirectory: "licenses").flatMap { try? String(contentsOf: $0, encoding: .utf8) } }
        return ([owner] + texts).compactMap(\.self).joined(separator: "\n\n")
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
    @State private var paragraphs: [String] = []

    var body: some View {
        Page {
            // Lazy, as those of the crates are long.
            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(paragraphs.indices, id: \.self) {
                    Text(verbatim: paragraphs[$0]).type(.stamp).foregroundStyle(.ink2).textSelection(.enabled)
                }
            }
        }
        .onAppear { paragraphs = licence.text.components(separatedBy: "\n\n") }
        .pageTitle(licence.rawValue)
    }
}
