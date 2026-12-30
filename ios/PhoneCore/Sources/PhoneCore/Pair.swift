// Pairs the phone with itself, without a computer: the owner picks this app in Settings (iOS 27), and iOS calls in.
//
// Adapted from Mobile Dive, iOS/Native/Pair.rs, Copyright 2026 PallavAg, Apache-2.0, and Freefall, mac/src/invitation.rs,
// Copyright (c) 2026 Senol Dogan, MIT. Changed: one request to offer and one to accept, other names, our own errors.
// The licences are in ios/licenses.
import Foundation
import PhoneBytes
import PhonePairing
import Synchronization

/// An offer to be paired with. The app announces it with Bonjour as `_remotepairing-pairable-host._tcp`.
final class Offer: Sendable {
    static let stopped = "stopped"

    private let file: RpPairingFile
    private let info: PairableHostInfo
    private let listener: Listener
    /// Who a call may come from. nil: this phone only.
    private let caller: String?
    private let state = Mutex<(isStopped: Bool, work: Task<Data, Error>?)>((false, nil))

    /// `name`: what Settings shows.
    init(_ name: String, caller: String? = nil) throws {
        file = .generate(name)
        var info = PairableHostInfo.generate(name, "Mac17,7")
        // iOS asks the owner itself; a code to copy from one app into another adds nothing.
        info.allowsPinlessPairing = true
        self.info = info
        self.caller = caller
        listener = try Listener()
    }

    var port: UInt16 { listener.port }

    /// The name to announce it with.
    var service: String { file.identifier }

    var txt: [String: String] { info.mdnsTxtRecords(service) }

    func stop() {
        state.withLock {
            $0.isStopped = true
            $0.work?.cancel()
        }
        listener.close()
    }

    /// Waits until the owner has agreed in Settings. The answer lets whoever has it into the phone.
    func accept() async throws -> Data {
        let work = state.withLock { state -> Task<Data, Error>? in
            if !state.isStopped { state.work = Task { try await calls() } }
            return state.isStopped ? nil : state.work
        }
        guard let work else { throw Failure(Self.stopped) }
        do { return try await work.value } catch { throw state.withLock(\.isStopped) ? Failure(Self.stopped) : error }
    }

    private func calls() async throws -> Data {
        while true {
            let (stream, from) = try await listener.accept()
            // Others on the Wi-Fi see the offer, too. It is for this phone only.
            guard try caller.map({ $0 == from }) ?? Interface.all().contains(where: { $0.address == from }) else {
                stream.close()
                continue
            }
            let host = PairableHost(.newDevice(stream), info), new = file
            let paired = try? await within("pairing", 75) {
                var file = new
                try await host.accept(&file)
                return try file.toBytes()
            }
            stream.close()
            // Until then iOS may call and hang up again, or the owner say no at first.
            if let paired { return paired }
            try Task.checkCancellation()
        }
    }
}
