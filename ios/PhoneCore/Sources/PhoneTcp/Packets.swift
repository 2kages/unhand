// Ported from jktcp 0.1.8, src/packets.rs, Copyright (c) 2026 Jackson Coxson, MIT (ios/licenses/jktcp-MIT.txt).
// Without IPv4 and UDP: the tunnel into the phone carries IPv6, and nothing of ours speaks UDP.
import Foundation
import PhoneBytes

extension UnsafeRawBufferPointer {
    /// The number that starts at `offset`, big end first.
    func number<T: FixedWidthInteger>(_ offset: Int, as type: T.Type = T.self) -> T {
        T(bigEndian: loadUnaligned(fromByteOffset: offset, as: type))
    }

    func data(_ range: Range<Int>) -> Data { Data(UnsafeRawBufferPointer(rebasing: self[range])) }
}

extension Data {
    mutating func append<T: FixedWidthInteger>(number: T) {
        Swift.withUnsafeBytes(of: number.bigEndian) { append(contentsOf: $0) }
    }
}

struct Ipv6Packet {
    static let header = 40
    static let tcp: UInt8 = 6

    let nextHeader: UInt8
    let payload: Data

    /// The 16 bytes of an address written as text.
    static func address(_ text: String) -> Data? {
        var address = in6_addr()
        guard inet_pton(AF_INET6, text, &address) == 1 else { return nil }
        return withUnsafeBytes(of: address) { Data($0) }
    }

    /// The packet that `bytes` start with, and how long it is; nil while not all of it is there. Throws if it is none:
    /// then there is no telling where the next one would start.
    static func parse(_ bytes: UnsafeRawBufferPointer) throws -> (packet: Ipv6Packet, length: Int)? {
        guard bytes.count >= header else { return nil }
        guard bytes[0] >> 4 == 6 else { throw Failure("invalid IPv6 packet") }
        let length = header + Int(bytes.number(4, as: UInt16.self))
        guard bytes.count >= length else { return nil }
        return (Ipv6Packet(nextHeader: bytes[6], payload: bytes.data(header..<length)), length)
    }

    static func create(source: Data, destination: Data, nextHeader: UInt8 = tcp, hopLimit: UInt8 = 255, payload: Data) -> Data {
        var packet = Data(capacity: header + payload.count)
        packet.append(contentsOf: [6 << 4, 0, 0, 0])
        packet.append(number: UInt16(payload.count))
        packet.append(contentsOf: [nextHeader, hopLimit])
        packet.append(source)
        packet.append(destination)
        packet.append(payload)
        return packet
    }
}

struct TcpFlags: OptionSet {
    let rawValue: UInt8
    static let fin = TcpFlags(rawValue: 1), syn = TcpFlags(rawValue: 2), rst = TcpFlags(rawValue: 4)
    static let psh = TcpFlags(rawValue: 8), ack = TcpFlags(rawValue: 16), urg = TcpFlags(rawValue: 32)
}

struct TcpPacket {
    var sourcePort, destinationPort: UInt16
    var sequenceNumber, acknowledgmentNumber: UInt32
    var flags: TcpFlags
    var windowSize: UInt16
    var options = Data()
    var payload = Data()

    /// The checksum is not looked at: what carries the packets has checked them.
    static func parse(_ packet: Data) throws -> TcpPacket {
        try packet.withUnsafeBytes { bytes in
            guard bytes.count >= 20 else { throw Failure("Not enough bytes for TCP header") }
            let start = Int(bytes[12] >> 4) * 4
            return TcpPacket(
                sourcePort: bytes.number(0), destinationPort: bytes.number(2),
                sequenceNumber: bytes.number(4), acknowledgmentNumber: bytes.number(8),
                flags: TcpFlags(rawValue: bytes[13] & 0x3f), windowSize: bytes.number(14),
                options: start > 20 && start <= bytes.count ? bytes.data(20..<start) : Data(),
                payload: bytes.count > start ? bytes.data(start..<bytes.count) : Data())
        }
    }

    /// Its bytes between two addresses. Options are filled up to a multiple of four with "no operation".
    func create(source: Data, destination: Data) -> Data {
        let padding = (4 - options.count % 4) % 4
        var packet = Data(capacity: 20 + options.count + padding + payload.count)
        packet.append(number: sourcePort)
        packet.append(number: destinationPort)
        packet.append(number: sequenceNumber)
        packet.append(number: acknowledgmentNumber)
        packet.append(UInt8(5 + (options.count + padding) / 4) << 4)
        packet.append(flags.rawValue)
        packet.append(number: windowSize)
        packet.append(contentsOf: [0, 0, 0, 0]) // the checksum, for now, and the urgent pointer
        packet.append(options)
        packet.append(contentsOf: repeatElement(1, count: padding))
        packet.append(payload)
        let sum = Self.checksum(packet, source: source, destination: destination)
        packet[16] = UInt8(sum >> 8)
        packet[17] = UInt8(sum & 0xff)
        return packet
    }

    /// Over the addresses, the length, the protocol and the segment. 0 for a segment that carries its right checksum.
    static func checksum(_ segment: Data, source: Data, destination: Data) -> UInt16 {
        // The sum comes out the same whatever the order of bytes and the width it is made in, so it is made in words as
        // they lie in memory and turned round at the end.
        var sum = UInt64(UInt32(segment.count).bigEndian) + UInt64(UInt32(Ipv6Packet.tcp).bigEndian)
        for part in [source, destination, segment] {
            part.withUnsafeBytes { bytes in
                var at = 0
                while at + 4 <= bytes.count {
                    sum += UInt64(bytes.loadUnaligned(fromByteOffset: at, as: UInt32.self))
                    at += 4
                }
                var last: UInt32 = 0
                withUnsafeMutableBytes(of: &last) { $0.copyBytes(from: bytes[at...]) }
                sum += UInt64(last)
            }
        }
        while sum >> 16 != 0 { sum = sum & 0xffff + sum >> 16 }
        return ~UInt16(bigEndian: UInt16(sum))
    }
}

func windowScaleOption(_ shift: UInt8) -> Data { Data([3, 3, min(shift, 14)]) }

/// By how many bits the other side's windows are to be shifted, if its options say so.
func parseWindowScale(_ options: Data) -> UInt8? {
    let options = [UInt8](options)
    var i = 0
    while i < options.count, options[i] != 0 {
        if options[i] == 1 { i += 1; continue }
        guard i + 1 < options.count, options[i + 1] >= 2 else { return nil }
        if options[i] == 3 { return i + 2 < options.count && options[i + 1] == 3 ? min(options[i + 2], 14) : nil }
        i += Int(options[i + 1])
    }
    return nil
}
