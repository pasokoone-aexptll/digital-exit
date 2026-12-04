import CoreLocation
import Foundation

@MainActor protocol LocationSource: AnyObject {
    func requestPermission() async -> Bool
    func cancelPermissionRequest()
    func updates(background: Bool) -> AsyncStream<LocationEvent>
    func suspend()
    func stop()
}
enum LocationEvent: Sendable {
    case sample(LocationSample), unavailable, permissionLost, permissionRestored
}

@MainActor final class PhoneLocationSource: NSObject, LocationSource, @preconcurrency CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var permissionWaiters: [CheckedContinuation<Bool, Never>] = []
    private var continuation: AsyncStream<LocationEvent>.Continuation?
    private var task: Task<Void, Never>?
    private var background: CLBackgroundActivitySession?
    override init() { super.init(); manager.delegate = self }
    func requestPermission() async -> Bool {
        if manager.authorizationStatus == .notDetermined {
            return await withCheckedContinuation { waiter in
                permissionWaiters.append(waiter)
                manager.requestWhenInUseAuthorization()
            }
        }
        return manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways
    }
    func cancelPermissionRequest() {
        // OS の許可 dialog 自体は閉じられない。入街側の待機だけを解除する。
        let waiters = permissionWaiters; permissionWaiters.removeAll()
        waiters.forEach { $0.resume(returning: false) }
    }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        guard status != .notDetermined else { return }
        let allowed = status == .authorizedWhenInUse || status == .authorizedAlways
        let waiters = permissionWaiters; permissionWaiters.removeAll()
        waiters.forEach { $0.resume(returning: allowed) }
        continuation?.yield(allowed ? .permissionRestored : .permissionLost)
    }
    func updates(background enabled: Bool) -> AsyncStream<LocationEvent> {
        stop()
        let (stream, continuation) = AsyncStream<LocationEvent>.makeStream()
        self.continuation = continuation
        if enabled { background = CLBackgroundActivitySession() }
        task = Task {
            do {
                for try await update in CLLocationUpdate.liveUpdates() {
                    guard !Task.isCancelled else { break }
                    if let location = update.location {
                        continuation.yield(.sample(LocationSample(
                            coordinate: GeoCoordinate(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude),
                            measuredAt: location.timestamp, accuracy: location.horizontalAccuracy)))
                    } else { continuation.yield(.unavailable) }
                }
            } catch { if !Task.isCancelled { continuation.yield(.unavailable) } }
        }
        return stream
    }
    func suspend() {
        task?.cancel(); task = nil
        background?.invalidate(); background = nil
    }
    func stop() {
        task?.cancel(); task = nil
        background?.invalidate(); background = nil
        continuation?.finish(); continuation = nil
    }
}

// 観測・API・意思の記録を持たない、地図の矢印専用の部品。
@MainActor final class MapLocator {
    enum Result: Equatable { case located(GeoCoordinate), permissionRequired, failed
        var messageKey: String? {
            switch self { case .located: nil; case .permissionRequired: "txt.entry.location_denied"; case .failed: "txt.map.locate_failed" }
        }
    }
    private let source: any LocationSource
    private let clock: ClockSource
    private let sleep: @Sendable (TimeInterval) async throws -> Void
    init(source: any LocationSource, clock: ClockSource = .continuous,
         sleep: @escaping @Sendable (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }) {
        self.source = source; self.clock = clock; self.sleep = sleep
    }
    func locate(reviewCoordinate: GeoCoordinate? = nil) async -> Result {
        guard await source.requestPermission() else { return .permissionRequired }
        if let reviewCoordinate { return .located(reviewCoordinate) }
        let (events, continuation) = AsyncStream<LocationEvent?>.makeStream()
        let updates = source.updates(background: false)
        let receiver = Task { for await event in updates { continuation.yield(event) } }
        let timeout = Task { do { try await sleep(LocationRules.locateTimeout); continuation.yield(nil) } catch {} }
        defer { receiver.cancel(); timeout.cancel(); source.stop(); continuation.finish() }
        for await event in events {
            if Task.isCancelled { return .failed }
            guard let event else { return .failed }
            switch event {
            case .sample(let sample):
                if sample.coordinate.valid && clock.wall().timeIntervalSince(sample.measuredAt) <= LocationRules.locateAge { return .located(sample.coordinate) }
            case .permissionLost: return .permissionRequired
            default: break
            }
        }
        return .failed
    }
}
