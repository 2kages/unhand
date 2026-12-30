// The phone only gives a full-size PNG (5 to 7 MB). It is read row by row and halved, so the picture never lies unpacked in
// memory: iOS ends a tunnel extension that uses more than 50 MB. ImageIO unpacks all of it, so it only writes the JPEG.
import Compression
import Foundation
import ImageIO
import PhoneBytes
import UniformTypeIdentifiers

enum Picture {
    /// Pixels of the phone's screen to one pixel of the picture. Places given to the AI count in the picture's pixels.
    static let shrink = 2

    /// The picture as a JPEG, and its size.
    static func shrunk(_ png: Data) throws -> (jpeg: Data, width: Int, height: Int) {
        try autoreleasepool {
            var rows = try Rows(png)
            let (width, height) = (rows.width / shrink, rows.height / shrink)
            guard width > 0, height > 0 else { throw bad }
            var small = Data(count: width * height * 3)
            var sums = [Int](repeating: 0, count: width * 3)
            for y in 0..<height {
                for _ in 0..<shrink {
                    try rows.next()
                    rows.row.withUnsafeBufferPointer { row in
                        sums.withUnsafeMutableBufferPointer { sums in
                            for x in 0..<width * shrink {
                                let (from, to) = (x * rows.pixel, x / shrink * 3)
                                // Of two bytes to a sample the first is the larger part.
                                for c in 0..<3 { sums[to + c] += Int(row[from + c * rows.sample]) }
                            }
                        }
                    }
                }
                small.withUnsafeMutableBytes { (small: UnsafeMutableRawBufferPointer) in
                    for i in 0..<width * 3 { (small[y * width * 3 + i], sums[i]) = (UInt8(sums[i] / (shrink * shrink)), 0) }
                }
            }
            let jpeg = NSMutableData()
            guard let pixels = CGDataProvider(data: small as CFData),
                  let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 24, bytesPerRow: width * 3, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: [], provider: pixels, decode: nil, shouldInterpolate: false, intent: .defaultIntent),
                  let file = CGImageDestinationCreateWithData(jpeg, UTType.jpeg.identifier as CFString, 1, nil) else { throw bad }
            CGImageDestinationAddImage(file, image, [kCGImageDestinationLossyCompressionQuality: 0.5] as CFDictionary)
            guard CGImageDestinationFinalize(file) else { throw bad }
            return (jpeg as Data, width, height)
        }
    }

    private static let bad = Failure("picture: unexpected format")

    /// The rows of a PNG with 8 or 16 bits to a sample, in colour, one after the other.
    private struct Rows {
        let width: Int, height: Int
        /// Bytes to a sample, and to a pixel.
        let sample: Int, pixel: Int
        /// The present one.
        private(set) var row: [UInt8]
        private var above: [UInt8]
        private let unpacked: InputFilter<Data>

        init(_ png: Data) throws {
            guard png.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) else { throw bad }
            var at = png.startIndex + 8
            /// The parts a PNG consists of: a length, a name, that many bytes, a checksum.
            let part = { () throws -> (name: Data, body: Data) in
                guard at + 8 <= png.endIndex else { throw bad }
                let size = png[at..<at + 4].reduce(0) { $0 << 8 | Int($1) }, body = at + 8
                guard body + size + 4 <= png.endIndex else { throw bad }
                defer { at = body + size + 4 }
                return (png[at + 4..<body], png[body..<body + size])
            }
            let (name, head) = try part()
            guard name.elementsEqual("IHDR".utf8), head.count == 13 else { throw bad }
            let number = { (from: Int) in head.dropFirst(from).prefix(4).reduce(0) { $0 << 8 | Int($1) } }
            let (depth, colour, interlaced) = (head[head.startIndex + 8], head[head.startIndex + 9], head[head.startIndex + 12])
            guard [8, 16].contains(depth), [2, 6].contains(colour), interlaced == 0, (1...10_000).contains(number(0)), (1...10_000).contains(number(4)) else { throw bad }
            (width, height, sample) = (number(0), number(4), Int(depth) / 8)
            pixel = sample * (colour == 6 ? 4 : 3)
            row = [UInt8](repeating: 0, count: width * pixel)
            above = row
            /// Two bytes come before what is packed. They may lie in a part of their own.
            var skip = 2
            unpacked = try InputFilter(.decompress, using: .zlib) { _ in
                while let (name, body) = try? part(), !name.elementsEqual("IEND".utf8) {
                    guard name.elementsEqual("IDAT".utf8) else { continue }
                    let rest = body.dropFirst(skip)
                    skip -= body.count - rest.count
                    if !rest.isEmpty { return rest }
                }
                return nil
            }
        }

        /// Goes on to the next one. Every row begins with how it was made smaller: which neighbours were taken from its bytes.
        mutating func next() throws {
            swap(&row, &above)
            var got = Data(capacity: row.count + 1)
            while got.count <= row.count {
                guard let more = try? unpacked.readData(ofLength: row.count + 1 - got.count), !more.isEmpty else { throw Failure("picture: too short") }
                got.append(more)
            }
            let pixel = pixel
            try got.withUnsafeBytes { got in
                try row.withUnsafeMutableBufferPointer { row in
                    try above.withUnsafeBufferPointer { above in
                        let count = row.count
                        switch got[0] {
                        case 0: for i in 0..<count { row[i] = got[i + 1] }
                        case 1: for i in 0..<count { row[i] = got[i + 1] &+ (i < pixel ? 0 : row[i - pixel]) }
                        case 2: for i in 0..<count { row[i] = got[i + 1] &+ above[i] }
                        case 3: for i in 0..<count { row[i] = got[i + 1] &+ UInt8((Int(i < pixel ? 0 : row[i - pixel]) + Int(above[i])) / 2) }
                        case 4:
                            for i in 0..<count {
                                let (a, b, c) = (Int(i < pixel ? 0 : row[i - pixel]), Int(above[i]), Int(i < pixel ? 0 : above[i - pixel]))
                                let (pa, pb, pc) = (abs(b - c), abs(a - c), abs(a + b - 2 * c))
                                row[i] = got[i + 1] &+ UInt8(pa <= pb && pa <= pc ? a : pb <= pc ? b : c)
                            }
                        default: throw bad
                        }
                    }
                }
            }
        }
    }
}
