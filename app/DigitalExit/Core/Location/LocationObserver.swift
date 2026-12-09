import Foundation
import Observation

enum VisitLocationState: String, Sendable {
    case notJoined = "not_joined", observing, ghost, offline
    case noLocation = "no_location", expired, ended, checkRequired = "check_required"
    case updateFailed = "update_failed", otherDevice = "other_device"
    case permissionLost = "location_permission_lost", permissionRequired = "location_permission_required"
    case exitPending = "exit_pending", switchingToGhost = "switching_to_ghost"
    case exiting, switchingToPublic = "switching_to_public"
    var messageKey: String {
        switch self {
        case .permissionRequired: "txt.entry.location_denied"
        case .permissionLost: "txt.state.location_lost"
        default: "txt.state." + rawValue
        }
    }
}
struct ObservedVisit: Sendable {
    let id: UUID
    var expiresAt: Date
    var isWriter: Bool
    var ghost: Bool
    var modeVersion: Int
}
struct LocationHooks {
    var resume: @MainActor () async -> Void = {}
    var exitPending: @MainActor (UUID) async -> Void = { _ in }
    var publicObservation: @MainActor ([String: JSONValue]) async -> Bool = { _ in false }
    var notify: @MainActor (String) -> Void = { _ in }
}

@MainActor @Observable final class LocationObserver {
    private(set) var state: VisitLocationState = .notJoined
    private(set) var currentPoint: PlanePoint?
    private(set) var latestCoordinate: GeoCoordinate?
    private(set) var area: StreetArea?
    private(set) var visit: ObservedVisit
    @ObservationIgnored private let api: any StreetCalling
    @ObservationIgnored private let serverClock: ServerClock
    @ObservationIgnored private let connection: ConnectionState
    @ObservationIgnored private let store: IntentStore
    @ObservationIgnored private let source: any LocationSource
    @ObservationIgnored private let clock: ClockSource
    @ObservationIgnored private let hooks: LocationHooks
    @ObservationIgnored private let review: Bool
    @ObservationIgnored private var started: Date?
    @ObservationIgnored private var lastMeasurement: Date?
    @ObservationIgnored private var lastUsable: Date?
    @ObservationIgnored private var acceptedAt: Date?
    @ObservationIgnored private var outside = OutsideConfirmation()
    @ObservationIgnored private var pending: IntentRecord.UnsentPresence?
    @ObservationIgnored private var retryAfter: Date?
    @ObservationIgnored private var reviewNext: Date?
    @ObservationIgnored private var pendingTimer = false
    @ObservationIgnored private var anchor: (date: Date, tick: TimeInterval)?
    @ObservationIgnored private var active = false
    @ObservationIgnored private var permissionDenied = false
    @ObservationIgnored private var switchingToGhost = false
    @ObservationIgnored private var generation = UUID()
    @ObservationIgnored private var receiver: Task<Void, Never>?
    @ObservationIgnored private var worker: Task<Void, Never>?
    @ObservationIgnored private var timer: Task<Void, Never>?
    @ObservationIgnored private var expiration: Task<Void, Never>?
    @ObservationIgnored private var queue: AsyncStream<Event>.Continuation?
    private enum Event { case location(LocationEvent), deadline }

    init(visit: ObservedVisit, api: any StreetCalling, serverClock: ServerClock, connection: ConnectionState,
         store: IntentStore, source: any LocationSource, clock: ClockSource = .continuous,
         review: Bool = false, hooks: LocationHooks = LocationHooks()) {
        self.visit = visit; self.api = api; self.serverClock = serverClock; self.connection = connection
        self.store = store; self.source = source; self.clock = clock; self.review = review; self.hooks = hooks
    }
    // P-24 は開始前に writer と退出意思を渡す。開始時にも永続記録を確かめる。
    func start(automatic: Bool = true, clockReady: Bool = false) async {
        stop()
        let token = generation
        do {
            let record = try await store.read()
            guard record.exit == nil else { state = .exitPending; return }
            guard visit.isWriter else { state = .otherDevice; return }
            state = .offline
            if !clockReady { try await serverClock.waitUntilSynchronized(using: api, connection: connection) }
            guard generation == token, !Task.isCancelled else { return }
            area = try StreetArea(response: await api.call("street_get", payload: [:]))
            guard generation == token else { return }
            let now = try await serverClock.now()
            guard now < visit.expiresAt else { state = .expired; return }
            anchor = (now, clock.monotonic())
            pendingTimer = false
            reviewNext = now; retryAfter = nil
            started = now; lastUsable = nil; lastMeasurement = nil; acceptedAt = nil
            outside = OutsideConfirmation()
            pending = record.visit == visit.id ? record.unsentPresence : nil
            currentPoint = pending.map { PlanePoint(x: $0.gridX, y: $0.gridY) }
            active = true; permissionDenied = false
            state = visit.ghost ? .ghost : .observing
            if automatic { beginEvents(); armExpiration() }
        } catch { state = error as? ClientFailure == .offline ? .offline : .updateFailed }
    }
    func stop() {
        generation = UUID(); active = false
        timer?.cancel(); expiration?.cancel(); receiver?.cancel(); worker?.cancel()
        timer = nil; receiver = nil; worker = nil; queue?.finish(); queue = nil; source.stop()
    }
    func setSwitchingToGhost(_ value: Bool) {
        switchingToGhost = value
        if value { state = .switchingToGhost }
        Task { await armTimer() }
    }
    func acceptMode(ghost: Bool, version: Int, expires: Date?) {
        visit.ghost = ghost; visit.modeVersion = version; switchingToGhost = false
        if let expires { visit.expiresAt = expires }
        currentPoint = nil; pending = nil
        state = ghost ? .ghost : .observing
    }
    private func beginEvents() {
        let (events, continuation) = AsyncStream<Event>.makeStream()
        queue = continuation
        if !review { attachSource() }
        worker = Task { [weak self] in
            for await event in events {
                guard let self, !Task.isCancelled else { break }
                switch event {
                case .location(let value): await self.receive(value)
                case .deadline: await self.deadline()
                }
                await self.armTimer()
            }
        }
        if review { continuation.yield(.deadline) }
        Task { await armTimer() }
    }
    private func armExpiration() {
        expiration?.cancel()
        guard active, queue != nil, let now = localNow else { return }
        let delay = max(0, visit.expiresAt.timeIntervalSince(now))
        expiration = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(delay))
                guard let self, self.active, let now = self.localNow, now >= self.visit.expiresAt else { return }
                // 通信を待つイベント列とは別に期限を守る。遅い応答は generation で捨てる。
                self.finish(.expired)
            } catch {}
        }
    }
    private func attachSource() {
        receiver?.cancel()
        let updates = source.updates(background: true)
        receiver = Task { [weak self] in
            for await event in updates {
                guard !Task.isCancelled else { break }
                self?.queue?.yield(.location(event))
            }
        }
    }
    private func armTimer() async {
        timer?.cancel()
        guard active, let now = localNow else { return }
        var deadlines = [visit.expiresAt]
        if !permissionDenied, !switchingToGhost {
            if review { deadlines.append(reviewNext ?? visit.expiresAt) }
            else if state != .noLocation { deadlines.append((lastUsable ?? started ?? now).addingTimeInterval(LocationRules.noLocation)) }
            if pendingTimer, pending != nil, !visit.ghost, let acceptedAt { deadlines.append(acceptedAt.addingTimeInterval(LocationRules.pointInterval)) }
        }
        let next = min(visit.expiresAt, max(deadlines.min()!, retryAfter ?? now))
        let delay = max(0, next.timeIntervalSince(now))
        timer = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(delay)); self?.queue?.yield(.deadline) } catch {}
        }
    }
    // 呼び出しはイベント列で直列化する。テストは同じ入口に時刻と位置の表を渡す。
    func receive(_ event: LocationEvent) async {
        guard active else { return }
        switch event {
        case .permissionLost:
            permissionDenied = true; state = .permissionLost; source.suspend()
            // delegate は残し、許可が戻った合図を受け取る。
            return
        case .permissionRestored:
            if permissionDenied { Task { await start() } }
            return
        case .unavailable: return
        case .sample(let sample):
            guard !review, !permissionDenied else { return }
            await process(sample)
        }
    }
    private var localNow: Date? { anchor.map { $0.date.addingTimeInterval(clock.monotonic() - $0.tick) } }
    private func process(_ sample: LocationSample) async {
        // 負数・非有限の精度は無効な位置として、状態や最終使用時刻を変えずに捨てる。
        guard sample.coordinate.valid, sample.accuracy.isFinite, sample.accuracy >= 0 else { return }
        if await serverClock.needsSynchronization() {
            state = .offline
            do { try await serverClock.synchronize(using: api, connection: connection) } catch { return }
            return // ずれたときに来た位置は使わない。
        }
        guard let now = try? await serverClock.now(), let started else { return }
        let measured = now.addingTimeInterval(sample.measuredAt.timeIntervalSince(clock.wall()))
        guard now.timeIntervalSince(measured) <= LocationRules.maximumAge, measured >= started,
              lastMeasurement.map({ measured >= $0 }) ?? true else { return }
        guard now < visit.expiresAt else { finish(.expired); return }
        lastMeasurement = measured; lastUsable = now; latestCoordinate = sample.coordinate
        state = visit.ghost ? .ghost : .observing
        guard !switchingToGhost else { state = .switchingToGhost; return }
        let token = generation
        do {
            let updated = try StreetArea(response: await api.call("street_get", payload: [:]))
            guard generation == token else { return }
            if area?.version != updated.version { outside = OutsideConfirmation() }
            area = updated
        } catch {
            // 取得済みの範囲で外の確定を続ける。通信がなくても退出意思を守る。
            if error as? ClientFailure != .offline || area == nil { await failed(error, outside: false); return }
        }
        guard let area else { return }
        let point = StreetProjection.project(sample.coordinate)
        let verdict = StreetArea.verdict(distance: StreetArea.signedDistance(point, polygon: area.polygon), accuracy: sample.accuracy)
        let observation = LocationSample(coordinate: sample.coordinate, measuredAt: measured, accuracy: sample.accuracy)
        if outside.accept(verdict, at: measured) { await send(observation, outside: true, point: nil); return }
        guard verdict == .inside else { return }
        let chosen = PresencePoint.choose(current: currentPoint, position: point, accuracy: sample.accuracy)
        if visit.ghost, sample.accuracy <= LocationRules.pointAccuracy, let chosen {
            var record: IntentRecord
            do { record = try await store.read() } catch { state = .updateFailed; return }
            if record.modeChange?.ghost == false {
                let sequence: Int
                do { sequence = try await store.nextObservation(visit: visit.id) } catch { state = .updateFailed; return }
                let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                let body: [String: JSONValue] = ["visit_id": .id(visit.id), "seq": .number(Double(sequence)),
                    "area_version": .number(Double(area.version)), "observed_at": .string(f.string(from: measured)),
                    "accuracy_m": .number(sample.accuracy), "verdict": .string("inside"),
                    "point": .object(["x": .number(chosen.x), "y": .number(chosen.y)])]
                if await hooks.publicObservation(body) { return }
            }
        }
        if !visit.ghost, let chosen, chosen != currentPoint {
            currentPoint = chosen; pendingTimer = true
            pending = IntentRecord.UnsentPresence(gridX: chosen.x, gridY: chosen.y, observedAt: measured, accuracy: sample.accuracy)
            do { try await persistPending() } catch { state = .updateFailed; return }
        } else if !visit.ghost, let unsent = pending, !pendingTimer {
            // 通信失敗後は新しい中の観測に未送信の点を添える。30秒待ちの点は元の時刻を守る。
            pending = IntentRecord.UnsentPresence(gridX: unsent.gridX, gridY: unsent.gridY, observedAt: measured, accuracy: sample.accuracy)
            do { try await persistPending() } catch { state = .updateFailed; return }
        }
        await sendIfDue(now: now, observation: observation)
    }
    private func sendIfDue(now: Date, observation: LocationSample) async {
        if !visit.ghost, let pending, acceptedAt.map({ now.timeIntervalSince($0) >= LocationRules.pointInterval }) ?? true {
            await send(LocationSample(coordinate: observation.coordinate, measuredAt: pending.observedAt, accuracy: pending.accuracy),
                       outside: false, point: PlanePoint(x: pending.gridX, y: pending.gridY))
        } else if acceptedAt.map({ now.timeIntervalSince($0) >= LocationRules.heartbeatInterval }) ?? true {
            await send(observation, outside: false, point: nil)
        }
    }
    func deadline() async {
        guard active else { return }
        if let now = localNow, now >= visit.expiresAt { finish(.expired); return }
        if await serverClock.needsSynchronization() {
            do { try await serverClock.synchronize(using: api, connection: connection) }
            catch { state = .offline; retryAfter = localNow?.addingTimeInterval(DeviceRules.retryInitial); return }
        }
        retryAfter = nil
        guard let now = try? await serverClock.now() else { return }
        guard now < visit.expiresAt else { finish(.expired); return }
        guard !permissionDenied, !switchingToGhost else { return }
        if review, let area {
            reviewNext = now.addingTimeInterval(LocationRules.heartbeatInterval)
            await processReview(area.reviewCoordinate, now: now)
            return
        }
        if now.timeIntervalSince(lastUsable ?? started ?? now) >= LocationRules.noLocation { state = .noLocation }
        if pendingTimer, !visit.ghost, let pending, let acceptedAt, now.timeIntervalSince(acceptedAt) >= LocationRules.pointInterval {
            await send(LocationSample(coordinate: GeoCoordinate(latitude: 0, longitude: 0), measuredAt: pending.observedAt, accuracy: pending.accuracy),
                       outside: false, point: PlanePoint(x: pending.gridX, y: pending.gridY))
        }
    }
    private func processReview(_ coordinate: GeoCoordinate, now: Date) async {
        // 実機の位置列を購読しない。合成位置も通常と同じ計算・送信経路を使う。
        await process(LocationSample(coordinate: coordinate, measuredAt: clock.wall(), accuracy: 0))
    }
    private func persistPending() async throws {
        let id = visit.id, point = pending
        try await store.update { record in
            guard record.exit == nil else { return }
            record.visit = id; record.unsentPresence = point
        }
    }
    private func send(_ observation: LocationSample, outside isOutside: Bool, point: PlanePoint?) async {
        guard active, !switchingToGhost, let area else { return }
        pendingTimer = false
        let token = generation
        do {
            let now = try await serverClock.now()
            guard now < visit.expiresAt else { finish(.expired); return }
            guard try await store.read().exit == nil else { finish(.exitPending); return }
            let sequence = try await store.nextObservation(visit: visit.id)
            let formatter = ISO8601DateFormatter(); formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            var body: [String: JSONValue] = ["visit_id": .id(visit.id), "seq": .number(Double(sequence)),
                "area_version": .number(Double(area.version)), "observed_at": .string(formatter.string(from: observation.measuredAt)),
                "accuracy_m": .number(observation.accuracy), "verdict": .string(isOutside ? "outside" : "inside"),
                "mode_version": .number(Double(visit.modeVersion))]
            if let point, !visit.ghost, !isOutside { body["point"] = .object(["x": .number(point.x), "y": .number(point.y)]) }
            let response = try await api.call("visit_observe", payload: body)
            guard generation == token else { return }
            switch response["result"].string {
            case "accepted":
                acceptedAt = try await serverClock.now()
                anchor = (acceptedAt!, clock.monotonic())
                if let expires = ServerClock.date(response["visit"]["expires_at"]) { visit.expiresAt = expires }
                armExpiration()
                if point != nil { pending = nil; try await persistPending() }
                state = visit.ghost ? .ghost : .observing
            case "ended":
                finish(.ended)
                if isOutside { hooks.notify("txt.exit.notification") }
            case "ignored": break
            default: state = .updateFailed
            }
        } catch { if generation == token { await failed(error, outside: isOutside) } }
    }
    private func failed(_ error: any Error, outside isOutside: Bool) async {
        if error as? ClientFailure == .offline {
            state = .offline
            if isOutside {
                do {
                    let id = visit.id
                    try await store.update { record in
                        record.exit = IntentRecord.Exit(visit: id, reason: "outside"); record.unsentPresence = nil
                    }
                    finish(.exitPending); hooks.notify("txt.exit.notification"); await hooks.exitPending(visit.id)
                } catch {
                    finish(.exitPending); hooks.notify("txt.exit.notification"); await hooks.exitPending(visit.id)
                }
            }
        } else if let error = error as? APIError {
            switch error.word {
            case "wrong_writer", "area_changed", "version_conflict": finish(.checkRequired); await hooks.resume()
            case "inactive_visit", "membership_required", "unauthorized": finish(.checkRequired)
            default: state = .updateFailed
            }
        } else if error as? ClientFailure == .staleSession { finish(.checkRequired) }
        else { state = .updateFailed }
    }
    private func finish(_ state: VisitLocationState) { stop(); self.state = state }
}
