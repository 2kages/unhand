import SwiftUI

/// A real screenshot of what the owner will see outside of this app, cut to the part that matters, with a frame around what to tap.
struct Shot {
    /// In `shots`.
    let file: String
    let says: LocalizedStringResource
    /// Left, top, right and bottom, in % of the whole picture.
    let mark: [CGFloat]
    /// Where the cut begins, in % of the height.
    var top: CGFloat = 0

    /// How much of the height is seen.
    static let part: CGFloat = 0.56
    var image: UIImage? {
        Bundle.main.url(forResource: file, withExtension: "webp", subdirectory: "shots").flatMap { UIImage(contentsOfFile: $0.path) }
    }

    // MARK: the pages

    /// The pages of Settings, in its language. Files called `rebuilt-*` are stand-ins.
    /// TODO: real ones, from an iPhone with iOS 27.
    static func settings(_ name: String, _ says: LocalizedStringResource, en: [CGFloat], vi: [CGFloat]? = nil, top: CGFloat = 0) -> Shot? {
        Language.ofPhone.map { Shot(file: "ios/\($0)/\(name)", says: says, mark: $0 == .vi ? vi ?? en : en, top: top) }
    }
    static let search = settings("settings-search-paste", .shotSearch, en: [8, 48.8, 21.5, 52.8], vi: [8, 48.6, 18, 52.6], top: 10)
    static let developerMode = [
        search,
        settings("rebuilt-restart-sheet", .shotDevRestart, en: [13, 55.2, 49.5, 60.8], vi: [13, 57.1, 49.5, 62.7], top: 13),
        settings("rebuilt-turn-on-alert", .shotDevTurnOn, en: [50.5, 57.5, 87, 63.1], vi: [50.5, 59.6, 87, 65.5], top: 16),
    ].compactMap(\.self)
    static let pair = [search, settings("rebuilt-developer-mode-on", .shotPairRow, en: [5, 39.3, 95, 45.2], top: 2)].compactMap(\.self)

    static let chatGPT = [
        Shot(file: "web/add-menu", says: .shotGptAdd, mark: [40, 16.6, 94, 21]),
        Shot(file: "web/form", says: .shotGptUrl, mark: [8.5, 48.2, 91.5, 52.8], top: 12),
        Shot(file: "web/form-bottom", says: .shotGptCreate, mark: [51, 90.6, 92, 95.5], top: 44),
    ]
}

/// Screenshots, one at a time; the next can be swiped to. They take the room that the page has left. If Settings speaks a language
/// that there are no pictures of, `lines` stand here.
struct Shots: View {
    let shots: [Shot]
    var lines: [LocalizedStringResource] = []
    @State private var shown: Int? = 0

    /// The caption, the dots, and what is between them.
    private static let below: CGFloat = 96
    private static let least: CGFloat = 236

    var body: some View {
        if shots.isEmpty {
            NumberedLines(lines: lines).padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 160, maxHeight: .infinity)
        } else {
            GeometryReader { room in
                VStack(spacing: 12) {
                    ScrollView(.horizontal) {
                        HStack(alignment: .top, spacing: 14) {
                            ForEach(shots.indices, id: \.self) { figure($0, in: room.size).id($0) }
                        }
                        .scrollTargetLayout()
                        .padding(.horizontal, 6)
                    }
                    .scrollTargetBehavior(.viewAligned)
                    .scrollPosition(id: $shown)
                    .scrollIndicators(.hidden)
                    .scrollClipDisabled()
                    if shots.count > 1 { dots }
                }
                .frame(width: room.size.width, height: room.size.height)
            }
            .frame(minHeight: Self.least, idealHeight: Self.least, maxHeight: .infinity)
        }
    }

    private func figure(_ index: Int, in room: CGSize) -> some View {
        let shot = shots[index], image = shot.image, size = image?.size ?? CGSize(width: 1, height: 2)
        let ratio = size.height / size.width // of the whole picture
        let width = max(60, min(room.width * 0.84, (room.height - Self.below) / (ratio * Shot.part)))
        let whole = width * ratio
        return VStack(alignment: .leading, spacing: 10) {
            Color.white
                .frame(width: width, height: whole * Shot.part)
                .overlay(alignment: .topLeading) {
                    if let image {
                        Image(uiImage: image).resizable().frame(width: width, height: whole)
                            .overlay(alignment: .topLeading) { frame(shot.mark, on: CGSize(width: width, height: whole)) }
                            .offset(y: -whole * shot.top / 100)
                    }
                }
                .clipShape(.rect(cornerRadius: 18))
                .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(.ink.opacity(0.14)) }
            HStack(alignment: .top, spacing: 8) {
                if shots.count > 1 { NumberDisc(number: index + 1, size: 22) }
                Text(shot.says).type(.bodyMedium).foregroundStyle(.ink).lineLimit(3).fixedSize(horizontal: false, vertical: true)
            }
            // A small picture still leaves its words the room for two lines.
            .frame(width: max(width, 200), alignment: .leading)
        }
        .accessibilityElement()
        .accessibilityLabel(Text(shot.says))
    }

    private func frame(_ mark: [CGFloat], on size: CGSize) -> some View {
        let at = CGRect(x: mark[0] * size.width / 100, y: mark[1] * size.height / 100,
                        width: (mark[2] - mark[0]) * size.width / 100, height: (mark[3] - mark[1]) * size.height / 100).insetBy(dx: -5, dy: -5)
        return RoundedRectangle(cornerRadius: 12).strokeBorder(.liveFill, lineWidth: 3)
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.white, lineWidth: 2).padding(-2) }
            .frame(width: at.width, height: at.height).offset(x: at.minX, y: at.minY)
    }

    private var dots: some View {
        HStack(spacing: 6) {
            ForEach(shots.indices, id: \.self) { Circle().fill($0 == shown ?? 0 ? .ink : .outline.opacity(0.5)).frame(width: 6, height: 6) }
        }
        .frame(maxWidth: .infinity).accessibilityHidden(true)
    }
}
