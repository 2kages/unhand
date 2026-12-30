import ImageIO
import SwiftUI

/// A screenshot from the history, read only as large as it is shown: a conversation may have a hundred of them.
struct Picture: View {
    let file: URL
    /// The room it gets. It keeps its own proportions.
    let size: CGSize
    let corner: CGFloat
    @State private var image: UIImage?
    @Environment(\.displayScale) private var scale

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFit()
                    .clipShape(.rect(cornerRadius: corner))
                    .overlay { RoundedRectangle(cornerRadius: corner).strokeBorder(Color.hairline) }
            } else {
                RoundedRectangle(cornerRadius: corner).fill(.raised).frame(width: size.width, height: size.height)
            }
        }
        .frame(maxWidth: size.width, maxHeight: size.height, alignment: .topLeading)
        .accessibilityElement().accessibilityLabel(Text(.callPicture))
        .task(id: file) { image = await Self.read(file, size.height * scale) }
    }

    @concurrent private static func read(_ file: URL, _ height: CGFloat) async -> UIImage? {
        let how: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: height, kCGImageSourceCreateThumbnailWithTransform: true]
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, how as CFDictionary).map { UIImage(cgImage: $0) }
    }
}
