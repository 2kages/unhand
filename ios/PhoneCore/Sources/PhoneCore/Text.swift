// Text as the phone and the AI mean it: by Unicode's single signs, where a Swift `Character` may be several of them.
import Foundation

extension String {
    init(_ signs: some Sequence<Unicode.Scalar>) {
        var view = UnicodeScalarView()
        view.append(contentsOf: signs)
        self.init(view)
    }

    func prefix(scalars count: Int) -> String { String(unicodeScalars.prefix(count)) }

    /// Its words, whatever space there is around them.
    var words: [String] { unicodeScalars.split { $0.properties.isWhitespace }.map { String($0) } }

    /// On one line, with one space between words.
    var cleaned: String { words.joined(separator: " ") }

    /// Without the space at both ends.
    var trimmed: String {
        let isSpace = { (sign: Unicode.Scalar) in sign.properties.isWhitespace }
        guard let first = unicodeScalars.firstIndex(where: { !isSpace($0) }), let last = unicodeScalars.lastIndex(where: { !isSpace($0) }) else { return "" }
        return String(unicodeScalars[first...last])
    }

    /// The same signs, in the same order: "ệ" as one sign is not "ệ" as three, which `==` takes for equal.
    func same(_ other: String) -> Bool { utf8.elementsEqual(other.utf8) }

    func has(_ part: String) -> Bool {
        let (whole, part) = (Array(utf8), Array(part.utf8))
        guard let first = part.first else { return true }
        guard whole.count >= part.count else { return false }
        return (0...whole.count - part.count).contains { whole[$0] == first && whole[$0..<$0 + part.count].elementsEqual(part) }
    }

    func starts(_ part: String) -> Bool { utf8.starts(with: part.utf8) }
}
