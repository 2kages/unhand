@preconcurrency import BackgroundTasks
import Network
import UIKit

/// Pairs the phone with itself: this app offers itself in Settings › Privacy & Security › Developer Mode, and the owner
/// picks it there. For iOS 27.
///
/// The offer by Bonjour and the task that keeps the app awake are adapted from Mobile Dive, iOS/App/SelfPair.swift,
/// Copyright 2026 PallavAg, Apache-2.0 (licenses/Apache-2.0.txt). Changed: one request to our own core, other reasons for a
/// failure, other words, a limit of four minutes.
@MainActor
final class Pairing: NSObject, @MainActor NetServiceDelegate {
    private static let identifier = Bundle.main.bundleIdentifier! + ".pairing"
    /// iOS ends the app if it is told about the same task twice.
    private static var isRegistered = false
    private static weak var current: Pairing?

    private var onOffer: () -> Void = {}
    private var isDenied = false
    private var work: BGContinuedProcessingTask?
    private var background = UIBackgroundTaskIdentifier.invalid

    /// `onOffer`: Settings shows the app now. The answer lets whoever has it into the phone.
    func run(onOffer: @escaping () -> Void) async throws -> Data {
        // Settings looks for something to pair with on the Wi-Fi only.
        guard await Self.isOnWifi() else { throw Core.Failure(why: "no-wifi") }
        self.onOffer = onOffer
        let offer = try await Core.ask("offer", ["name": "PhoneConnector"])
        guard let name = offer["service"] as? String, let port = offer["port"] as? Int32, let txt = offer["txt"] as? [String: String] else { throw Core.Failure(why: "offer") }
        let service = NetService(domain: "local.", type: "_remotepairing-pairable-host._tcp.", name: name, port: port)
        service.delegate = self
        service.setTXTRecord(NetService.data(fromTXTRecord: txt.mapValues { Data($0.utf8) }))
        service.publish(options: .noAutoRename)
        stayAwake()
        let limit = Task { [self] in
            for second in 0..<240 {
                try await Task.sleep(for: .seconds(1))
                work?.progress.completedUnitCount = Int64(second)
            }
            cancel()
        }
        defer {
            limit.cancel()
            service.stop()
            fallAsleep()
        }
        do {
            let answer = try await Core.ask("accept")
            guard let record = (answer["pairing"] as? String).flatMap({ Data(base64Encoded: $0) }) else { throw Core.Failure(why: "accept") }
            work?.updateTitle(String(localized: .obPairTaskDone), subtitle: String(localized: .obPairTaskDoneBody))
            return record
        } catch where isDenied {
            throw Core.Failure(why: "local-network")
        }
    }

    func cancel() { _ = try? Core.call("withdraw") }

    /// Whether the phone is on Wi-Fi: now, and after every change.
    static func wifi() -> AsyncStream<Bool> {
        AsyncStream { told in
            let monitor = NWPathMonitor(requiredInterfaceType: .wifi)
            monitor.pathUpdateHandler = { told.yield($0.status == .satisfied) }
            told.onTermination = { _ in monitor.cancel() }
            monitor.start(queue: .main)
        }
    }

    private static func isOnWifi() async -> Bool {
        for await isOn in wifi() { return isOn }
        return false
    }

    func netServiceDidPublish(_ sender: NetService) { onOffer() }

    func netService(_ sender: NetService, didNotPublish errorDict: [String: NSNumber]) {
        isDenied = true
        cancel()
    }

    // MARK: while the owner is in Settings

    /// iOS stops an app half a minute after it left the screen, which is too short to find the page in Settings. This kind
    /// of task runs on, and iOS shows it with a bar and a stop button.
    private func stayAwake() {
        background = UIApplication.shared.beginBackgroundTask { [weak self] in MainActor.assumeIsolated { self?.endBackground() } }
        Self.current = self
        if !Self.isRegistered {
            Self.isRegistered = BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.identifier, using: .main) { task in
                MainActor.assumeIsolated {
                    guard let pairing = Self.current, let task = task as? BGContinuedProcessingTask else { return task.setTaskCompleted(success: false) }
                    task.progress.totalUnitCount = 240
                    task.expirationHandler = { _ = try? Core.call("withdraw") }
                    pairing.work = task
                }
            }
        }
        let request = BGContinuedProcessingTaskRequest(
            identifier: Self.identifier,
            title: String(localized: .obPairTaskTitle),
            subtitle: String(localized: .obPairTaskBody(page: developerModePage))
        )
        request.strategy = .fail
        DispatchQueue.global(qos: .userInitiated).async { try? BGTaskScheduler.shared.submit(request) }
    }

    private func fallAsleep() {
        Self.current = nil
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.identifier)
        work?.setTaskCompleted(success: true)
        work = nil
        endBackground()
    }

    private func endBackground() {
        UIApplication.shared.endBackgroundTask(background)
        background = .invalid
    }
}
