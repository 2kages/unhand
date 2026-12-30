import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import PhoneCore

/// A PNG of this size, drawn by `paint`.
private func png(_ width: Int, _ height: Int, _ paint: (CGContext) -> Void) -> Data {
    let page = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    paint(page)
    let data = NSMutableData(), file = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(file, page.makeImage()!, nil)
    #expect(CGImageDestinationFinalize(file))
    return data as Data
}

@Test func halvesAPicture() throws {
    // left half red, right half blue
    let full = png(64, 32) { page in
        page.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        page.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
        page.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
        page.fill(CGRect(x: 32, y: 0, width: 32, height: 32))
    }
    let (jpeg, width, height) = try Picture.shrunk(full)
    #expect(width == 32 && height == 16 && jpeg.starts(with: [0xFF, 0xD8]))
    let image = try #require(CGImageSourceCreateWithData(jpeg as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) })
    #expect(image.width == 32 && image.height == 16)
    var pixels = [UInt8](repeating: 0, count: 32 * 16 * 4)
    pixels.withUnsafeMutableBytes { CGContext(data: $0.baseAddress, width: 32, height: 16, bitsPerComponent: 8, bytesPerRow: 128, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!.draw(image, in: CGRect(x: 0, y: 0, width: 32, height: 16)) }
    #expect(pixels[4 * 4] > 230 && pixels[4 * 4 + 2] < 30 && pixels[27 * 4] < 30 && pixels[27 * 4 + 2] > 230)
    #expect(throws: (any Error).self) { try Picture.shrunk(jpeg) }
    #expect(throws: (any Error).self) { try Picture.shrunk(Data([1, 2, 3])) }
}

/// Two bytes to a sample, and content for which a PNG uses every way it has to make rows smaller.
@Test func readsEveryKindOfRow() throws {
    let (width, height) = (300, 200)
    var pixels = [UInt16](repeating: 0xFFFF, count: width * height * 4), dice = SystemRandomNumberGenerator()
    let value = { (x: Int, y: Int, c: Int) in [x * 255 / width, y * 255 / height, (x + y) / 2][c] }
    for y in 0..<height { for x in 0..<width { for c in 0..<3 { pixels[(y * width + x) * 4 + c] = UInt16(value(x, y, c)) << 8 | UInt16.random(in: 0..<256, using: &dice) } } }
    let info = CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder16Little.rawValue
    let full = pixels.withUnsafeMutableBytes { CGContext(data: $0.baseAddress, width: width, height: height, bitsPerComponent: 16, bytesPerRow: width * 8, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info)!.makeImage()! }
    let data = NSMutableData(), file = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(file, full, nil)
    #expect(CGImageDestinationFinalize(file))
    let small = try Picture.shrunk(data as Data)
    let image = try #require(CGImageSourceCreateWithData(small.jpeg as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) })
    var got = [UInt8](repeating: 0, count: 150 * 100 * 4)
    got.withUnsafeMutableBytes { CGContext(data: $0.baseAddress, width: 150, height: 100, bitsPerComponent: 8, bytesPerRow: 600, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!.draw(image, in: CGRect(x: 0, y: 0, width: 150, height: 100)) }
    for y in 0..<100 { for x in 0..<150 { for c in 0..<3 where abs(Int(got[(y * 150 + x) * 4 + c]) - value(2 * x, 2 * y, c)) > 12 { Issue.record("\(x),\(y),\(c)"); return } } }
    #expect(throws: (any Error).self) { try Picture.shrunk((data as Data).prefix(data.count / 2)) }
}
