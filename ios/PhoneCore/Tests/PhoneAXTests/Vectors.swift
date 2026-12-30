import Foundation
@testable import PhoneAX

/// What the Rust code sent and made of answers: ios/core/examples/vectors_phoneax.rs.
enum Vectors {
    static let all: [String: Any] = {
        let url = Bundle.module.url(forResource: "Vectors/ax", withExtension: "json")!
        return try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    }()
    static func list(_ name: String) -> [[String: Any]] { all[name] as! [[String: Any]] }
}

func bytes(_ hex: Any?) -> [UInt8] {
    let digits = Array((hex as! String).utf8).map { $0 < 0x3a ? $0 - 0x30 : $0 - 0x57 }
    return stride(from: 0, to: digits.count, by: 2).map { digits[$0] << 4 | digits[$0 + 1] }
}

func hex(_ bytes: some Sequence<UInt8>) -> String { bytes.map { String(format: "%02x", $0) }.joined() }

private func bits(_ number: Double) -> String { String(number.bitPattern, radix: 16) }

extension Obj {
    /// As `told` in the Rust code writes it down.
    var told: String {
        func list(_ parts: [String]) -> String { parts.joined(separator: ",") }
        switch self {
        case .null: return "null"
        case .bool(let b): return "\(b)"
        case .int(let i): return "i\(i)"
        case .real(let f): return "r" + bits(f)
        case .str(let s): return "s\(s.utf8.count):\(s)"
        case .data(let d): return "d" + hex(d)
        case .array(let a): return "[" + list(a.map(\.told)) + "]"
        case .dict(let d): return "{" + list(d.map { $0.key.told + "=" + $0.value.told }) + "}"
        case .rect(let f): return "rect(" + list([f.x, f.y, f.w, f.h].map(bits)) + ")"
        case .point(let p): return "point(" + list([p.x, p.y].map(bits)) + ")"
        case .object(let name, let fields): return name + "(" + list(fields.map { $0.name + "=" + $0.value.told }) + ")"
        }
    }

    /// From `short` in the Rust code.
    init(short: Any) {
        guard let one = short as? [String: Any] else { self = .null; return }
        if let b = one["bool"] as? Bool { self = .bool(b) }
        else if let i = one["int"] as? String { self = .int(Int128(i)!) }
        else if let f = one["real"] as? String { self = .real(Double(bitPattern: UInt64(f)!)) }
        else if let s = one["str"] as? String { self = .str(s) }
        else if let a = one["array"] as? [Any] { self = .array(a.map(Obj.init(short:))) }
        else { self = .object(one["class"] as! String, (one["fields"] as! [[Any]]).map { Field(name: $0[0] as! String, value: Obj(short: $0[1])) }) }
    }
}

func named(_ object: ObjectRef?) -> String { object.map { "\($0.pid)/\($0.id)/\($0.isApp)" } ?? "nil" }

func told(_ frame: Frame?) -> String { frame.map { [$0.x, $0.y, $0.w, $0.h].map(bits).joined(separator: ",") } ?? "nil" }

extension Element {
    /// As `line` in the Rust code writes it down.
    var line: String {
        let texts = [label, value, placeholder, identifier, selectedText].map { "\($0.utf8.count):\($0)" }.joined(separator: "|")
        let flags = [isElement, enabled, selected, focused, visible, remote].map { $0 ? "1" : "0" }.joined()
        let point = activation.map { bits($0.x) + "," + bits($0.y) } ?? "nil"
        let range = selectedRange.map { "\($0.location)+\($0.length)" } ?? "nil"
        return "\(named(object)) p\(parent.map(String.init) ?? "nil") d\(depth) \(Node.kind(self)) t\(traits) x\(xcType) \(flags) "
            + "f\(told(frame)) a\(point) r\(range) u[\(userInputLabels.joined(separator: ";"))] \(texts)"
    }
}
