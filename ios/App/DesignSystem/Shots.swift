import SwiftUI

/// One thing to do outside of this app, with a real screenshot of it: cut close around what to tap, with a frame around that.
struct Shot {
    /// In `shots`. Nil: there is no picture of it.
    var file: String?
    let says: LocalizedStringResource
    /// Left, top, right and bottom, in % of the whole picture.
    var mark: [CGFloat] = [0, 0, 0, 0]
    /// Where the cut begins, in % of the height.
    var top: CGFloat = 0
    /// How much of the height is seen at most, in %.
    var span: CGFloat = 40

    var image: UIImage? {
        file.flatMap { Bundle.main.url(forResource: $0, withExtension: "webp", subdirectory: "shots") }.flatMap { UIImage(contentsOfFile: $0.path) }
    }

    // MARK: the pages

    /// The pages of Settings, in its language, which need not be that of the app. Files called `rebuilt-*` are stand-ins.
    /// TODO: real ones, from an iPhone with iOS 27.
    private static func settings(_ name: String, _ says: LocalizedStringResource, en: [CGFloat], vi: [CGFloat], top: (en: CGFloat, vi: CGFloat)) -> Shot {
        guard let language = Language.ofPhone else { return Shot(says: says) }
        let isVietnamese = language == .vi
        return Shot(file: "ios/\(language)/\(name)", says: says, mark: isVietnamese ? vi : en, top: isVietnamese ? top.vi : top.en, span: 24)
    }
    private static func paste(_ says: LocalizedStringResource) -> Shot {
        settings("settings-search-paste", says, en: [8, 48.8, 21.5, 52.8], vi: [8, 48.6, 18, 52.6], top: (42.6, 42.6))
    }
    static let developerMode = [
        paste(.obDevStepPaste),
        settings("rebuilt-developer-mode-off", .obDevStepSwitch(page: developerModePage), en: [73.5, 18.6, 90.2, 22.3], vi: [73.5, 18.6, 90.2, 22.3], top: (0.4, 0.4)),
        settings("rebuilt-restart-sheet", .obDevStepRestart, en: [13, 55.2, 49.5, 60.8], vi: [13, 57.1, 49.5, 62.7], top: (39.4, 39.7)),
    ]
    static let pair = [
        paste(.obPairStepPaste),
        settings("rebuilt-developer-mode-on", .obPairStepRow, en: [5, 39.3, 95, 45.2], vi: [5, 41.4, 95, 47.4], top: (34.6, 36.8)),
    ]
    static let chatGPT = [
        Shot(file: "web/add-menu", says: .shotGptAdd, mark: [40, 16.6, 94, 21]),
        Shot(file: "web/form", says: .shotGptUrlIos, mark: [8.5, 48.2, 91.5, 52.8], top: 23.6),
        Shot(file: "web/form-bottom", says: .shotGptCreate, mark: [51, 90.6, 92, 95.5], top: 60),
        Shot(file: "web/continue", says: .shotGptGo, mark: [13.5, 34, 85.5, 39.5], top: 10.4),
    ]
}

/// What to do in another app: one picture and its sentence at a time. They go on by themselves until the owner touches them.
struct ShotsPage<Dock: View>: View {
    let title: LocalizedStringResource
    let shots: [Shot]
    /// In place of the sentences: why the last try failed.
    var problem: String?
    var choices: AnyView?
    @ViewBuilder let dock: Dock
    @State private var shown = 0
    @State private var isTouched = false
    @Environment(\.accessibilityReduceMotion) private var isStill

    var body: some View {
        // iOS speaks a language of which there are no pictures.
        let isBare = shots.contains { $0.file == nil }
        StagePage(title: title, text: problem.map { "\($0)" }, sayings: isBare || problem != nil ? [] : shots.map(\.says), said: shown, choices: choices) {
            if isBare {
                NumberedLines(lines: shots.map(\.says)).padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 160, maxHeight: .infinity)
            } else {
                panel
            }
        } dock: { dock }
            .task(id: isTouched) {
                while !isTouched, !isStill, (try? await Task.sleep(for: .seconds(4))) != nil { go(1) }
            }
    }

    private var panel: some View {
        VStack(spacing: 12) {
            GeometryReader { picture(in: $0.size).frame(maxWidth: .infinity, maxHeight: .infinity) }
                .frame(minHeight: 130, idealHeight: Layout.isSmall ? 130 : 180, maxHeight: .infinity)
            HStack(spacing: 7) {
                ForEach(shots.indices, id: \.self) { Circle().fill($0 == shown ? .ink : .outline).frame(width: 7, height: 7) }
            }
        }
        .padding(EdgeInsets(top: 14, leading: 14, bottom: 12, trailing: 14))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.raised, in: .rect(cornerRadius: Layout.card))
        .contentShape(.rect)
        .gesture(DragGesture(minimumDistance: 20).onEnded {
            guard abs($0.translation.width) > 30 else { return }
            isTouched = true
            go($0.translation.width < 0 ? 1 : -1)
        })
        .onTapGesture { isTouched = true }
        .accessibilityHidden(true) // the sentences say the same
    }

    /// To the next picture, or to the one before.
    private func go(_ by: Int) { withAnimation(isStill ? nil : Motion.change) { shown = (shown + by + shots.count) % shots.count } }

    /// As wide as the panel, so that it can be read. With less room it is cut shorter, around what to tap.
    private func picture(in room: CGSize) -> some View {
        let shot = shots[shown], width = room.width, whole = width * 2.167 // all of them have the shape of a phone
        let full = whole * shot.span / 100, seen = min(full, room.height)
        let middle = ((shot.mark[1] + shot.mark[3]) / 2 - shot.top) / 100 * whole
        let up = min(0, max(seen - full, seen / 2 - middle))
        return Color.white
            .frame(width: width, height: seen)
            .overlay(alignment: .topLeading) {
                if let image = shot.image {
                    Image(uiImage: image).resizable().frame(width: width, height: whole)
                        .overlay(alignment: .topLeading) { frame(shot.mark, width, whole) }
                        .offset(y: up - whole * shot.top / 100)
                        .id(shown).transition(.opacity)
                }
            }
            .clipShape(.rect(cornerRadius: 18))
            .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(.ink.opacity(0.14)) }
    }

    private func frame(_ mark: [CGFloat], _ width: CGFloat, _ whole: CGFloat) -> some View {
        let at = CGRect(x: mark[0] * width / 100, y: mark[1] * whole / 100, width: (mark[2] - mark[0]) * width / 100, height: (mark[3] - mark[1]) * whole / 100).insetBy(dx: -5, dy: -5)
        return RoundedRectangle(cornerRadius: 12).strokeBorder(.liveFill, lineWidth: 3)
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.white, lineWidth: 2).padding(-2) }
            .frame(width: at.width, height: at.height).offset(x: at.minX, y: at.minY)
    }
}
