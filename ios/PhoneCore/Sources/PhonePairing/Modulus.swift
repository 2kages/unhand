import Foundation

/// Counting modulo a large odd number whose highest bit is set, as SRP needs it. Numbers are 64-bit words, lowest first,
/// as many as the modulus has, and below it. By Montgomery's method: without divisions.
struct Modulus: Sendable {
    typealias Number = [UInt64]

    private let n: Number
    private let inverse: UInt64 // -1/n modulo 2^64
    private let one: Number // 2^(64 * words) modulo n, which stands for 1 inside `product`
    private var square: Number // the same, squared
    let byteCount: Int

    init(_ bytes: Data) {
        precondition(bytes.count % 8 == 0 && bytes.first! & 0x80 != 0 && bytes.last! & 1 == 1)
        byteCount = bytes.count
        n = Self.words(bytes, bytes.count / 8)
        let low = n[0]
        inverse = 0 &- (0..<6).reduce(1 as UInt64) { inverse, _ in inverse &* (2 &- low &* inverse) }
        one = Self.minus(Number(repeating: 0, count: n.count), n).difference
        square = one
        for _ in 0..<bytes.count * 8 { square = plus(square, square) }
    }

    /// Big end first. Nil if it has more bytes than the modulus.
    func number(_ bytes: Data) -> Number? {
        guard bytes.count <= byteCount else { return nil }
        return reduced(Self.words(bytes, n.count), carry: false)
    }

    /// Big end first, without zeros in front; zero is one zero.
    func bytes(_ number: Number) -> Data {
        let all = number.reversed().reduce(into: Data()) { $0 += Data(bigEndian: $1) }
        let short = Data(all.drop { $0 == 0 })
        return short.isEmpty ? Data([0]) : short
    }

    func plus(_ a: Number, _ b: Number) -> Number {
        var sum = a
        var carry = false
        for i in sum.indices {
            let (half, first) = a[i].addingReportingOverflow(b[i])
            let (whole, second) = half.addingReportingOverflow(carry ? 1 : 0)
            (sum[i], carry) = (whole, first || second)
        }
        return reduced(sum, carry: carry)
    }

    func minus(_ a: Number, _ b: Number) -> Number {
        plus(a, Self.minus(n, b).difference)
    }

    func times(_ a: Number, _ b: Number) -> Number {
        product(product(a, b), square)
    }

    /// `exponent`: big end first, of any length.
    func power(_ base: Number, _ exponent: Data) -> Number {
        let base = product(base, square)
        var result = one
        for byte in exponent {
            for bit in (0..<8).reversed() {
                result = product(result, result)
                if byte >> bit & 1 == 1 { result = product(result, base) }
            }
        }
        var plain = Number(repeating: 0, count: n.count)
        plain[0] = 1
        return product(result, plain)
    }

    /// a * b / 2^(64 * words) modulo n.
    private func product(_ a: Number, _ b: Number) -> Number {
        let count = n.count
        var t = Number(repeating: 0, count: count + 1)
        var over: UInt64 = 0 // the word above `t`
        a.withUnsafeBufferPointer { a in b.withUnsafeBufferPointer { b in n.withUnsafeBufferPointer { n in t.withUnsafeMutableBufferPointer { t in
            for i in 0..<count {
                var carry: UInt64 = 0
                for j in 0..<count { (carry, t[j]) = Self.step(a[j], b[i], t[j], carry) }
                var overflow: Bool
                (t[count], overflow) = t[count].addingReportingOverflow(carry)
                over = overflow ? 1 : 0

                let m = t[0] &* inverse
                (carry, _) = Self.step(m, n[0], t[0], 0)
                for j in 1..<count { (carry, t[j - 1]) = Self.step(m, n[j], t[j], carry) }
                (t[count - 1], overflow) = t[count].addingReportingOverflow(carry)
                t[count] = over + (overflow ? 1 : 0)
            }
        } } } }
        return reduced(Number(t.prefix(count)), carry: t[count] != 0)
    }

    /// x * y + z + carry, which always fits two words.
    @inline(__always)
    private static func step(_ x: UInt64, _ y: UInt64, _ z: UInt64, _ carry: UInt64) -> (high: UInt64, low: UInt64) {
        let whole = x.multipliedFullWidth(by: y)
        let (first, one) = whole.low.addingReportingOverflow(z)
        let (second, two) = first.addingReportingOverflow(carry)
        return (whole.high &+ (one ? 1 : 0) &+ (two ? 1 : 0), second)
    }

    /// Less than twice the modulus comes in.
    private func reduced(_ a: Number, carry: Bool) -> Number {
        let (less, borrowed) = Self.minus(a, n)
        return carry || !borrowed ? less : a
    }

    private static func minus(_ a: Number, _ b: Number) -> (difference: Number, borrowed: Bool) {
        var difference = a
        var borrow = false
        for i in a.indices {
            let (half, first) = a[i].subtractingReportingOverflow(b[i])
            let (whole, second) = half.subtractingReportingOverflow(borrow ? 1 : 0)
            (difference[i], borrow) = (whole, first || second)
        }
        return (difference, borrow)
    }

    private static func words(_ bytes: Data, _ count: Int) -> Number {
        var words = Number(repeating: 0, count: count)
        for (i, byte) in bytes.reversed().enumerated() { words[i / 8] |= UInt64(byte) << UInt64(i % 8 * 8) }
        return words
    }
}
