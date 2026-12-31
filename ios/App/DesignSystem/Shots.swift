import SwiftUI

/// One thing to do outside of this app, with a real screenshot of it: cut to the part that matters, with a frame around what to tap.
struct Shot {
    /// In `shots`. Nil: there is no picture of it.
    var file: String?
    let says: LocalizedStringResource
    /// Left, top, right and bottom, in % of the whole picture.
    var mark: [CGFloat] = [0, 0, 0, 0]
    /// Where the cut begins, in % of the height.
    var top: CGFloat = 0

    /// How much of the height is seen at most.
    static let part: CGFloat = 0.34
    var image: UIImage? {
        file.flatMap { Bundle.main.url(forResource: $0, withExtension: "webp", subdirectory: "shots") }.flatMap { UIImage(contentsOfFile: $0.path) }
    }

    // MARK: the pages

    /// The pages of Settings, in its language, which need not be that of the app. Files called `rebuilt-*` are stand-ins.
    /// TODO: real ones, from an iPhone with iOS 27.
    static func settings(_ name: String, _ says: LocalizedStringResource, en: [CGFloat], vi: [CGFloat], top: CGFloat) -> Shot {
        guard let language = Language.ofPhone else { return Shot(says: says) }
        return Shot(file: "ios/\(language)/\(name)", says: says, mark: language == .vi ? vi : en, top: top)
    }
    static let search = settings("settings-search-paste", .shotSearchIos(page: developerModePage), en: [8, 48.8, 21.5, 52.8], vi: [8, 48.6, 18, 52.6], top: 29)
    /// Nothing else brings the owner back.
    static let back = Shot(says: .shotBack)
    static let developerMode = [
        search,
        settings("rebuilt-restart-sheet", .shotDevRestart, en: [13, 55.2, 49.5, 60.8], vi: [13, 57.1, 49.5, 62.7], top: 36.3),
        settings("rebuilt-turn-on-alert", .shotDevTurnOn, en: [50.5, 57.5, 87, 63.1], vi: [50.5, 59.6, 87, 65.5], top: 34.5),
        back,
    ]
    static let pair = [search, settings("rebuilt-developer-mode-on", .shotPairRowIos, en: [5, 39.3, 95, 45.2], vi: [5, 41.4, 95, 47.4], top: 15.5), back]

    static let chatGPT = [
        Shot(file: "web/add-menu", says: .shotGptAdd, mark: [40, 16.6, 94, 21]),
        Shot(file: "web/form", says: .shotGptUrlIos, mark: [8.5, 48.2, 91.5, 52.8], top: 23.6),
        Shot(file: "web/form-bottom", says: .shotGptCreate, mark: [51, 90.6, 92, 95.5], top: 66),
        Shot(file: "web/continue", says: .shotGptGo, mark: [13.5, 34, 85.5, 39.5], top: 10.4),
    ]
}

/// What to do in another app. All steps stand in view, as the button leads away from here; above them the screenshot of the bold one.
/// The pictures go on by themselves until the owner touches them. Without any picture the lines are larger.
struct Shots: View {
    let steps: [Shot]
    @State private var shown = 0
    @State private var isTouched = false
    @State private var room: CGFloat = 350
    @Environment(\.accessibilityReduceMotion) private var isStill

    var body: some View {
        if pictured.isEmpty {
            NumberedLines(lines: steps.map(\.says)).padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 160, maxHeight: .infinity)
        } else {
            VStack(spacing: 12) {
                GeometryReader { picture(height: $0.size.height).frame(maxWidth: .infinity) }
                    .frame(minHeight: 100, idealHeight: Layout.isSmall ? 100 : 130, maxHeight: whole * Shot.part)
                list
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { room = $0 }
            .task(id: isTouched) {
                while !isTouched, !isStill, (try? await Task.sleep(for: .seconds(4))) != nil { go(1) }
            }
        }
    }

    /// Those that have a picture.
    private var pictured: [Int] { steps.indices.filter { steps[$0].file != nil } }

    /// To the next picture, or to the one before.
    private func go(_ by: Int) {
        guard let place = pictured.firstIndex(of: shown) else { return }
        show(pictured[(place + by + pictured.count) % pictured.count])
    }

    private func show(_ step: Int) { withAnimation(isStill ? nil : Motion.change) { shown = step } }

    // MARK: the picture

    /// Always 84 % of the page, so that it can be read.
    private var width: CGFloat { (room + 2 * Layout.margin) * 0.84 }
    /// The height of the whole picture. All of them have the shape of a phone.
    private var whole: CGFloat { width * 2.167 }

    /// With less room it is cut shorter, around what to tap.
    private func picture(height: CGFloat) -> some View {
        let shot = steps[shown], full = whole * Shot.part, seen = min(full, height)
        let middle = ((shot.mark[1] + shot.mark[3]) / 2 - shot.top) / 100 * whole
        let up = min(0, max(seen - full, seen / 2 - middle))
        return Color.white
            .frame(width: width, height: seen)
            .overlay(alignment: .topLeading) {
                if let image = shot.image {
                    Image(uiImage: image).resizable().frame(width: width, height: whole)
                        .overlay(alignment: .topLeading) { frame(shot.mark) }
                        .offset(y: up - whole * shot.top / 100)
                        .id(shown).transition(.opacity)
                }
            }
            .clipShape(.rect(cornerRadius: 18))
            .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(.ink.opacity(0.14)) }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 20).onEnded {
                guard abs($0.translation.width) > 30 else { return }
                isTouched = true
                go($0.translation.width < 0 ? 1 : -1)
            })
            .onTapGesture { isTouched = true }
            .accessibilityHidden(true) // the bold line says the same
    }

    private func frame(_ mark: [CGFloat]) -> some View {
        let at = CGRect(x: mark[0] * width / 100, y: mark[1] * whole / 100, width: (mark[2] - mark[0]) * width / 100, height: (mark[3] - mark[1]) * whole / 100).insetBy(dx: -5, dy: -5)
        return RoundedRectangle(cornerRadius: 12).strokeBorder(.liveFill, lineWidth: 3)
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.white, lineWidth: 2).padding(-2) }
            .frame(width: at.width, height: at.height).offset(x: at.minX, y: at.minY)
    }

    // MARK: the steps

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(steps.indices, id: \.self) { index in
                let isNow = index == shown
                Button {
                    isTouched = true
                    if steps[index].file != nil { show(index) }
                } label: {
                    HStack(alignment: .top, spacing: 10) {
                        NumberDisc(number: index + 1, size: 22, isQuiet: !isNow).padding(.top, 1)
                        Text(steps[index].says).type(isNow ? .stepNow : .step).foregroundStyle(isNow ? .ink : .ink2).multilineTextAlignment(.leading)
                    }
                    .padding(.vertical, Layout.isSmall ? 1 : 3).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isNow ? .isSelected : [])
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
