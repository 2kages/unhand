import Foundation
import PhoneBytes
import Testing
@testable import PhoneAX

// Ported from iphone-control, the tests in crates/ictl-ax/src/dtx.rs.

private func word(_ value: Int) -> [UInt8] {
    var bytes: [UInt8] = []
    bytes.append(littleEndian: UInt32(value))
    return bytes
}

/// A fragment's header and its bytes.
func fragment(_ index: Int, of count: Int, _ data: [UInt8] = []) -> [UInt8] {
    word(0x1F3D_5B79) + word(32) + word(index | count << 16) + word(data.count) + word(5) + word(0) + word(0) + word(0) + data
}

func payload(_ type: UInt8, aux: Int = 0, total: Int = 0, _ body: [UInt8] = []) -> [UInt8] {
    word(Int(type)) + word(aux) + word(total) + word(0) + body
}

/// The first message in `bytes`, which come `step` at a time.
private func read(_ bytes: [UInt8], limit: Int = DtxReader.maxBytes, step: Int = 7) async throws -> DtxFrame {
    let (ours, theirs) = Pipe.pair()
    let writing = Task {
        for at in stride(from: 0, to: bytes.count, by: step) {
            try await theirs.write(Data(bytes[at..<min(at + step, bytes.count)]))
        }
        theirs.close()
    }
    defer { writing.cancel() }
    return try await DtxReader(ours, limit: limit).next()
}

private func refusal(_ bytes: [UInt8], limit: Int = DtxReader.maxBytes, step: Int = 7) async -> String {
    let error = await thrown { try await read(bytes, limit: limit, step: step) }.error
    return error?.description ?? "read"
}

struct DtxTests {
    @Test func aCallReadsBack() async throws {
        let f = try await read(invocation(9, "clientNeedsAccessibility:", [encodeScalar(.bool(true))], expectsReply: true))
        #expect(f.identifier == 9 && f.conversation == 0 && f.expectsReply && f.type == DtxFrame.invocation)
        #expect(f.selector == "clientNeedsAccessibility:")
        #expect(try decode(f.aux[0]) == .bool(true))
    }

    @Test func aReplyAnswersTheConversation() async throws {
        var asked = DtxFrame(identifier: 7, conversation: 0, channel: 2, expectsReply: true, type: DtxFrame.invocation)
        let ack = try await read(reply(asked))
        #expect(ack.identifier == 7 && ack.conversation == 1 && ack.channel == 2 && ack.type == DtxFrame.ack && !ack.expectsReply)
        #expect(ack.data.isEmpty && ack.selector == nil)
        let value = try await read(reply(asked, .int(7)))
        #expect(value.conversation == 1 && value.type == DtxFrame.returnValue && value.selector == nil)
        #expect(try decode(value.data) == .int(7))
        asked.conversation = .max
        #expect(try await read(reply(asked)).conversation == 0)
    }

    @Test func theWholeMessageIsLimitedAndNotEachFragment() async throws {
        func parts(_ n: Int) -> [UInt8] {
            let first = payload(3, total: 2 * n - 16) + [UInt8](repeating: 1, count: n - 16)
            return fragment(0, of: 3) + fragment(1, of: 3, first) + fragment(2, of: 3, [UInt8](repeating: 2, count: n))
        }
        #expect(try await read(parts(40), limit: 100).data.count == 64)
        #expect(await refusal(parts(60), limit: 100).contains("too large"))
        // More announced than comes.
        var cut = fragment(0, of: 1, [UInt8](repeating: 0, count: 10))
        cut.replaceSubrange(12..<16, with: word(50))
        #expect(await refusal(cut, limit: 100).contains("cut short"))
        #expect(await refusal([1, 2, 3]).contains("cut short"))
        #expect(await refusal([UInt8](repeating: 1, count: 40)).contains("not a DTX message"))
    }

    @Test func fragmentsWithoutEndAreRefused() async throws {
        let empty = (0...DtxReader.maxFragments).flatMap { fragment($0 % 100 + 1, of: 0xffff) }
        #expect(await refusal(empty, step: 1 << 16).contains("too many fragments"))
        #expect(try await read(fragment(0xfffe, of: 0xffff, payload(0))).type == DtxFrame.ack)
    }

    @Test func malformedFragmentsAndHeadsAreRefused() async throws {
        let head = payload(0)
        for bytes in [fragment(0, of: 0, head), fragment(3, of: 0, head), fragment(0, of: 3) + fragment(1, of: 0, head)] {
            #expect(await refusal(bytes).contains("fragment_count is 0"))
        }
        for bytes in [fragment(1, of: 1, head), fragment(0xffff, of: 0xffff, head), fragment(2, of: 1, head), fragment(0, of: 2) + fragment(2, of: 2, head)] {
            #expect(await refusal(bytes).contains("fragment_id"))
        }
        for count in [0, 4, 15] { #expect(await refusal(fragment(0, of: 1, [UInt8](repeating: 0, count: count))).contains("shorter than 16")) }
        for (aux, total, count) in [(8, 4, 8), (1, 0, 4)] {
            #expect(await refusal(fragment(0, of: 1, payload(2, aux: aux, total: total, [UInt8](repeating: 0, count: count)))).contains("total_length"))
        }
        for (total, count) in [(1, 0), (64, 8), (Int(UInt32.max), 0)] {
            #expect(await refusal(fragment(0, of: 1, payload(3, total: total, [UInt8](repeating: 0, count: count)))).contains("exceeds frame body"))
        }
    }

    @Test func bytesAfterTheMessageAreLeftOut() async throws {
        #expect(try await Array(read(fragment(0, of: 1, payload(3, total: 4, [1, 2, 3, 4]))).data) == [1, 2, 3, 4])
        #expect(try await Array(read(fragment(0, of: 1, payload(3, total: 4, [1, 2, 3, 4, 0xde, 0xad]))).data) == [1, 2, 3, 4])
        #expect(try await read(fragment(0, of: 1, payload(0, [UInt8](repeating: 0xff, count: 8)))).data.isEmpty)
        let arg = encodeScalar(.bool(true))
        var padded = invocation(12, "clientNeedsAccessibility:", [arg], expectsReply: true)
        padded.replaceSubrange(12..<16, with: word(padded.count - 32 + 4))
        let f = try await read(padded + [0xaa, 0xbb, 0xcc, 0xdd])
        #expect(f.aux.map(Array.init) == [arg] && f.selector == "clientNeedsAccessibility:")
    }

    @Test func messagesOnOneLineComeInOrder() async throws {
        let (ours, theirs) = Pipe.pair()
        let args = [[], encodeData(Array("hello".utf8)), encodeData([UInt8](repeating: 0xab, count: 4096)), encodeData([1])]
        try await theirs.write(Data(args.enumerated().flatMap { invocation(UInt32($0), "processDataFromHost:", [$1]) }))
        let reader = DtxReader(ours)
        for (id, arg) in args.enumerated() {
            let f = try await reader.next()
            #expect(f.identifier == id && f.selector == "processDataFromHost:" && f.aux.map(Array.init) == [arg])
        }
    }

    @Test func aMessageWithMalformedArgumentsIsStillRead() async throws {
        let (raw, name) = ([UInt8](repeating: 0xf0, count: 15), encodeScalar(.string("processDataFromRemoteDevice:")))
        let f = try await read(fragment(0, of: 1, payload(2, aux: raw.count, total: raw.count + name.count, raw + name)))
        #expect(f.aux.isEmpty && f.selector == "processDataFromRemoteDevice:")
    }
}
