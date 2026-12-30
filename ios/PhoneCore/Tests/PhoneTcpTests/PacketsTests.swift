import Foundation
import PhoneBytes
import Testing
@testable import PhoneTcp

let own = "fd12:3456:789a::1", peer = "fd12:3456:789a::ffff:fffe:2"
let ownAddress = Ipv6Packet.address(own)!, peerAddress = Ipv6Packet.address(peer)!

extension Data {
    init(hex: String) {
        let digits = [UInt8](hex.utf8).map { $0 < 58 ? $0 - 48 : $0 - 87 }
        self = Data(stride(from: 0, to: digits.count, by: 2).map { digits[$0] << 4 | digits[$0 + 1] })
    }
}

/// Same as in `ios/core/examples/vectors_tcp.rs`.
func pattern(_ from: Int, _ count: Int) -> Data { Data(whole[from..<from + count]) }

/// Made once, as making it is most of the work of a test without optimisation.
private let whole: Data = {
    var all = Data(count: 16 << 20)
    all.withUnsafeMutableBytes { (bytes: UnsafeMutableRawBufferPointer) in
        var i = 0
        while i < bytes.count {
            bytes[i] = UInt8(truncatingIfNeeded: i ^ (i >> 8) ^ (i >> 16))
            i += 1
        }
    }
    return all
}()

/// What `ios/core/examples/vectors_tcp.rs` printed.
struct Vectors: Decodable {
    struct Packet: Decodable {
        let from, to, window: UInt16, seq, ack: UInt32, flags: UInt8, options, payload, packet: String
    }

    struct Trace: Decodable, CustomTestStringConvertible {
        struct Step: Decodable {
            let `do`: String
            let out: [String]
            let connected: Bool?, ms: Int?, data: String?
            let seq, ack: UInt32?, flags: UInt8?, window: UInt16?, options, payload: String?
        }

        let name: String
        let steps: [Step]
        var testDescription: String { name }
    }

    let packets: [Packet], traces: [Trace]

    static let all = try! JSONDecoder().decode(Vectors.self, from: Data(contentsOf: Bundle.module.url(forResource: "tcp", withExtension: "json", subdirectory: "Vectors")!))
}

func parsed(_ bytes: Data) throws -> (packet: Ipv6Packet, length: Int)? { try bytes.withUnsafeBytes(Ipv6Packet.parse) }

@Test func packetsAreThoseOfTheRustCode() throws {
    #expect(Vectors.all.packets.count == 12)
    for v in Vectors.all.packets {
        let bytes = Data(hex: v.packet)
        let segment = TcpPacket(sourcePort: v.from, destinationPort: v.to, sequenceNumber: v.seq, acknowledgmentNumber: v.ack, flags: .init(rawValue: v.flags),
                                windowSize: v.window, options: Data(hex: v.options), payload: Data(hex: v.payload))
        #expect(Ipv6Packet.create(source: ownAddress, destination: peerAddress, payload: segment.create(source: ownAddress, destination: peerAddress)) == bytes)

        let (packet, length) = try #require(try parsed(bytes + [0x60, 0]))
        #expect(length == bytes.count && packet.nextHeader == Ipv6Packet.tcp)
        #expect(TcpPacket.checksum(packet.payload, source: ownAddress, destination: peerAddress) == 0)
        let read = try TcpPacket.parse(packet.payload)
        #expect(read.sourcePort == v.from && read.destinationPort == v.to && read.sequenceNumber == v.seq && read.acknowledgmentNumber == v.ack)
        #expect(read.flags.rawValue == v.flags && read.windowSize == v.window && read.payload == segment.payload)
        #expect(read.options == segment.options + Data(repeating: 1, count: (4 - segment.options.count % 4) % 4))
    }
}

@Test func packetsThatAreNotWhole() throws {
    let bytes = Data(hex: Vectors.all.packets[5].packet)
    for count in [0, 1, 39, 40, bytes.count - 1] { #expect(try parsed(bytes.prefix(count)) == nil) }
    #expect(throws: Failure.self) { try parsed(Data([0x45]) + bytes.dropFirst()) }
    #expect(throws: Failure.self) { try TcpPacket.parse(Data(count: 19)) }
    var short = Data(count: 24)
    short[12] = 0xf0 // says that it has more options than there are bytes
    #expect(try TcpPacket.parse(short).options.isEmpty && TcpPacket.parse(short).payload.isEmpty)
}

@Test func windowScale() {
    #expect(windowScaleOption(8) == Data([3, 3, 8]))
    #expect(windowScaleOption(20) == Data([3, 3, 14]))
    let cases: [([UInt8], UInt8?)] = [([], nil), ([3, 3, 6], 6), ([1, 1, 3, 3, 15], 14), ([2, 4, 4, 196, 1, 3, 3, 7], 7), ([0, 3, 3, 6], nil),
                                      ([3, 3], nil), ([3, 4, 1, 1], nil), ([2], nil), ([2, 1, 3, 3, 6], nil), ([2, 200, 3, 3, 6], nil), ([3], nil)]
    for (options, shift) in cases { #expect(parseWindowScale(Data(options)) == shift, "\(options)") }
}

@Test func addresses() {
    #expect(ownAddress == Data(hex: "fd123456789a00000000000000000001"))
    #expect(Ipv6Packet.address("10.7.0.1") == nil && Ipv6Packet.address("") == nil)
    #expect(throws: Failure.self) { try Adapter(tunnel: PhoneBytes.Pipe.pair().0, own: own, peer: "nowhere") }
}
