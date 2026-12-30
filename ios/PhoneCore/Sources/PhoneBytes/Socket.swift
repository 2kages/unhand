import Foundation

/// A connection of the system's own TCP. The system's sockets and not Network.framework, as what goes to the phone's own
/// services has to be bound to one interface by its number.
public final class Socket: ByteStream, @unchecked Sendable {
    private let port: Descriptor

    fileprivate init(_ port: Descriptor) { self.port = port }

    /// `host`: an address in numbers, IPv4 or IPv6. `interface`: the number of the only one it may leave by.
    public static func connect(host: String, port: UInt16, interface: UInt32? = nil) async throws -> Socket {
        var hints = addrinfo()
        (hints.ai_flags, hints.ai_socktype) = (AI_NUMERICHOST | AI_NUMERICSERV, SOCK_STREAM)
        var found: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, String(port), &hints, &found) == 0, let to = found?.pointee else { throw Failure("not an address: \(host)") }
        defer { freeaddrinfo(found) }
        let ours = try Descriptor(family: to.ai_family)
        if var interface {
            let isOld = to.ai_family == AF_INET
            try ours.use { setsockopt($0, isOld ? IPPROTO_IP : IPPROTO_IPV6, isOld ? IP_BOUND_IF : IPV6_BOUND_IF, &interface, 4) }
        }
        do { try ours.use { Darwin.connect($0, to.ai_addr, to.ai_addrlen) } } catch let error as POSIXError where error.code == .EINPROGRESS {
            try await ours.wait(for: .out)
            var why: Int32 = 0, size = socklen_t(4)
            try ours.use { getsockopt($0, SOL_SOCKET, SO_ERROR, &why, &size) }
            if why != 0 { throw POSIXError(POSIXErrorCode(rawValue: why) ?? .EIO) }
        }
        return Socket(ours)
    }

    public func read(upTo max: Int) async throws -> Data {
        var room = Data(count: min(max, 64 << 10))
        while true {
            let count = try room.withUnsafeMutableBytes { bytes in try port.attempt { recv($0, bytes.baseAddress, bytes.count, 0) } }
            if let count { return count == room.count ? room : Data(room.prefix(count)) } // a part would keep all of it
            try await port.wait(for: .in)
        }
    }

    public func write(_ data: Data) async throws {
        var rest = data[...]
        while !rest.isEmpty {
            let count = try rest.withUnsafeBytes { bytes in try port.attempt { send($0, bytes.baseAddress, bytes.count, 0) } }
            if let count { rest = rest.dropFirst(count) } else { try await port.wait(for: .out) }
        }
    }

    public func close() { port.close() }
}

/// Takes connections, on every interface, IPv4 as well as IPv6, at a port the system picks.
public final class Listener: Sendable {
    private let ours: Descriptor
    public let port: UInt16

    public init() throws {
        ours = try Descriptor(family: AF_INET6)
        var no: Int32 = 0
        try ours.use { setsockopt($0, IPPROTO_IPV6, IPV6_V6ONLY, &no, 4) }
        var at = sockaddr_in6()
        (at.sin6_len, at.sin6_family) = (UInt8(MemoryLayout<sockaddr_in6>.size), sa_family_t(AF_INET6))
        port = try withUnsafeMutablePointer(to: &at) { [ours] place in
            var size = socklen_t(place.pointee.sin6_len)
            return try place.withMemoryRebound(to: sockaddr.self, capacity: 1) { at in
                try ours.use { bind($0, at, size) }
                try ours.use { listen($0, 128) }
                try ours.use { getsockname($0, at, &size) }
                return at.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { UInt16(bigEndian: $0.pointee.sin6_port) }
            }
        }
    }

    /// The next caller, and the address it calls from, as `Interface.address` has it.
    public func accept() async throws -> (Socket, from: String) {
        while true {
            var from = sockaddr_storage(), size = socklen_t(MemoryLayout<sockaddr_storage>.size)
            let new = try withUnsafeMutablePointer(to: &from) {
                try $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { at in try ours.attempt { Int(Darwin.accept($0, at, &size)) } }
            }
            if let new {
                let caller = try Descriptor(Int32(new))
                return (Socket(caller), withUnsafePointer(to: &from) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { address($0) } } ?? "")
            }
            try await ours.wait(for: .in)
        }
    }

    public func close() { ours.close() }
}

/// One of the phone's interfaces with one of its addresses.
public struct Interface: Sendable {
    public let name: String
    public let index: UInt32
    /// In numbers, without the interface it belongs to.
    public let address: String

    public static func all() throws -> [Interface] {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { freeifaddrs(first) }
        return sequence(first: first) { $0?.pointee.ifa_next }.compactMap { entry in
            guard let entry = entry?.pointee, let at = entry.ifa_addr, let address = PhoneBytes.address(at) else { return nil }
            return Interface(name: String(cString: entry.ifa_name), index: if_nametoindex(entry.ifa_name), address: address)
        }
    }

    /// Whether it counts as mobile data. A tunnel counts as the network it is tied to.
    public var isMobile: Bool { Self.kind(name) == 5 } // IFRTYPE_FUNCTIONAL_CELLULAR in Apple's <net/if.h>

    /// What an interface counts as.
    static func kind(_ name: String) -> UInt32? {
        // `struct ifreq`: the name in 16 bytes, then the answer
        var request = [UInt8](repeating: 0, count: 32)
        request.replaceSubrange(0..<min(15, name.utf8.count), with: name.utf8.prefix(15))
        let asked = socket(AF_INET, SOCK_DGRAM, 0)
        guard asked >= 0 else { return nil }
        defer { Darwin.close(asked) }
        let SIOCGIFFUNCTIONALTYPE: UInt = 0xC020_69AD
        guard request.withUnsafeMutableBytes({ ioctl(asked, SIOCGIFFUNCTIONALTYPE, $0.baseAddress!) }) == 0 else { return nil }
        return request.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 16, as: UInt32.self) }
    }
}

/// An address in numbers. An IPv4 one that came in as IPv6 is written as IPv4. nil: neither.
private func address(_ at: UnsafePointer<sockaddr>) -> String? {
    var text = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
    switch Int32(at.pointee.sa_family) {
    case AF_INET:
        return at.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { at in
            var number = at.pointee.sin_addr
            return inet_ntop(AF_INET, &number, &text, socklen_t(text.count)).map { String(cString: $0) }
        }
    case AF_INET6:
        return at.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { at in
            var number = at.pointee.sin6_addr
            return withUnsafeMutableBytes(of: &number) { bytes in
                if bytes.prefix(12).elementsEqual([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xFF, 0xFF]) {
                    return inet_ntop(AF_INET, bytes.baseAddress! + 12, &text, socklen_t(text.count)).map { String(cString: $0) }
                }
                // The system may keep the interface's number in an address that is good on one interface only.
                if bytes[0] == 0xFE, bytes[1] & 0xC0 == 0x80 { (bytes[2], bytes[3]) = (0, 0) }
                return inet_ntop(AF_INET6, bytes.baseAddress!, &text, socklen_t(text.count)).map { String(cString: $0) }
            }
        }
    default: return nil
    }
}

/// A socket that never blocks a thread: who has to wait is told when the system says it goes on. Closed when nobody has it
/// any more.
private final class Descriptor: @unchecked Sendable {
    enum Way { case `in`, out }

    /// Who waits for one way, and the system's word for it, which is paused while nobody does.
    private struct Gate {
        let source: DispatchSourceProtocol
        var waiting: CheckedContinuation<Void, Never>?
    }

    private let number: Int32
    private let lock = NSLock()
    private var isClosed = false
    private var gates: [Way: Gate] = [:]

    convenience init(family: Int32) throws {
        let number = socket(family, SOCK_STREAM, 0)
        guard number >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        try self.init(number)
    }

    /// Takes over an open one.
    init(_ number: Int32) throws {
        self.number = number
        var yes: Int32 = 1
        guard fcntl(number, F_SETFL, O_NONBLOCK) == 0, setsockopt(number, SOL_SOCKET, SO_NOSIGPIPE, &yes, 4) == 0 else {
            let why = POSIXErrorCode(rawValue: errno) ?? .EIO
            Darwin.close(number)
            throw POSIXError(why)
        }
        let queue = DispatchQueue(label: "socket")
        let left = DispatchGroup() // the number may be used for something else only once the system watches it no more
        let sources: [(Way, DispatchSourceProtocol)] = [(.in, DispatchSource.makeReadSource(fileDescriptor: number, queue: queue)), (.out, DispatchSource.makeWriteSource(fileDescriptor: number, queue: queue))]
        for (way, source) in sources {
            left.enter()
            source.setCancelHandler { left.leave() }
            source.setEventHandler { [weak self] in self?.letGo(way) }
            gates[way] = Gate(source: source)
        }
        left.notify(queue: queue) { Darwin.close(number) }
    }

    deinit { close() }

    /// A call that answers -1 when it fails.
    @discardableResult
    func use(_ call: (Int32) -> Int32) throws -> Int32 {
        try lock.withLock {
            guard !isClosed else { throw Failure("closed") }
            let answer = call(number)
            guard answer >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
            return answer
        }
    }

    /// nil: not now, it would have to wait.
    func attempt(_ call: (Int32) -> Int) throws -> Int? {
        try lock.withLock {
            guard !isClosed else { throw Failure("closed") }
            while true {
                let answer = call(number)
                if answer >= 0 { return answer }
                switch errno {
                case EAGAIN: return nil
                case EINTR, ECONNABORTED: continue
                case let why: throw POSIXError(POSIXErrorCode(rawValue: why) ?? .EIO)
                }
            }
        }
    }

    func wait(for way: Way) async throws {
        try Task.checkCancellation()
        await withTaskCancellationHandler {
            await withCheckedContinuation { (told: CheckedContinuation<Void, Never>) in
                let mustWait = lock.withLock {
                    guard !isClosed, !Task.isCancelled else { return false }
                    gates[way]!.waiting = told
                    gates[way]!.source.resume()
                    return true
                }
                if !mustWait { told.resume() }
            }
        } onCancel: { letGo(way) }
        try Task.checkCancellation()
    }

    private func letGo(_ way: Way) {
        lock.withLock { () -> CheckedContinuation<Void, Never>? in
            guard !isClosed, let waiting = gates[way]?.waiting else { return nil }
            gates[way]!.waiting = nil
            gates[way]!.source.suspend()
            return waiting
        }?.resume()
    }

    func close() {
        let left = lock.withLock { () -> [Gate] in
            guard !isClosed else { return [] }
            isClosed = true
            defer { gates = [:] }
            return Array(gates.values)
        }
        for gate in left {
            // A source that is paused can neither be cancelled nor let go of.
            if gate.waiting == nil { gate.source.resume() }
            gate.source.cancel()
            gate.waiting?.resume()
        }
    }
}
