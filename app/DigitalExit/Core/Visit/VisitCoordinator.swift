import Foundation
import Observation

// アカウントのセッションごとに作り、相手が変わったら invalidate する。
@MainActor @Observable final class VisitCoordinator {
    static let minimumNFCEntryTime: TimeInterval = 3
    private(set) var localState: VisitLocationState = .notJoined
    private(set) var observer: LocationObserver?
    private(set) var entryState: String?
    private(set) var nfcStartedAt: TimeInterval?
    private(set) var stickerName: String?
    private(set) var messageKey: String?
    private(set) var ghost = false
    private(set) var visitCount = 0
    private(set) var joined = false
    var showsJoined: Bool { joined && ![.ended, .expired, .exitPending, .exiting, .notJoined, .otherDevice].contains(state) }
    var state: VisitLocationState {
        if let observed = observer?.state, [.ended, .expired, .exitPending, .permissionLost].contains(observed) { return observed }
        if [.observing, .ghost].contains(localState) { return observer?.state ?? localState }
        return localState
    }
    let api: any StreetCalling
    let store: IntentStore
    let serverClock: ServerClock
    let connection: ConnectionState
    private let source: any LocationSource
    private let nfc: any NFCReading
    private let clock: ClockSource
    private let sleep: @Sendable (TimeInterval) async throws -> Void
    private let notify: @MainActor (String) -> Void
    private let account: @MainActor () -> AccountAccess?
    private let automatic: Bool
    private var valid = true
    private var busy = false
    private enum EntryPhase { case waiting, sent, canceled }
    private var entryPhase: EntryPhase?
    private var modeSending = false
    private var clockPending = false
    private var exitRequested = false
    private var memoryExit: IntentRecord.Exit?
    private var retry: Task<Void, Never>?
    private var retryDelay = DeviceRules.retryInitial
    private var lastVisit: JSONValue = .null

    init(api: any StreetCalling, store: IntentStore, serverClock: ServerClock, connection: ConnectionState,
         source: any LocationSource, nfc: any NFCReading, clock: ClockSource = .continuous,
         automatic: Bool = true, account: @escaping @MainActor () -> AccountAccess?,
         notify: @escaping @MainActor (String) -> Void = ExitNotification.post,
         sleep: @escaping @Sendable (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }) {
        self.api = api; self.store = store; self.serverClock = serverClock; self.connection = connection
        self.source = source; self.nfc = nfc; self.clock = clock; self.automatic = automatic
        self.account = account; self.notify = notify; self.sleep = sleep
    }
    func invalidate() {
        valid = false; retry?.cancel(); nfc.cancel(); observer?.stop(); observer = nil; joined = false
    }
    private func check() throws { guard valid else { throw ClientFailure.staleSession } }
    private func call(_ operation: String, _ body: [String: JSONValue] = [:]) async throws -> JSONValue {
        try check()
        let result = try await api.call(operation, payload: body)
        try check(); return result
    }
    // 受付を呼んだ後は、sheet を閉じても処理と記録を維持する。
    @discardableResult func cancelEntryBeforeSending() -> Bool {
        guard entryPhase != .sent else { return false }
        if entryPhase == .waiting {
            entryPhase = .canceled
            source.cancelPermissionRequest()
            nfc.cancel()
        }
        return true
    }
    private func checkEntry() throws {
        try check()
        if entryPhase == .canceled { throw CancellationError() }
    }
    func enter() async {
        guard valid, !busy, !modeSending else { return }
        busy = true; entryPhase = .waiting
        defer { busy = false; entryPhase = nil; nfc.complete(success: entryState == "entry.st.success") }
        entryState = nil; messageKey = nil; nfcStartedAt = nil; stickerName = nil
        do {
            let allowed = await source.requestPermission()
            try checkEntry()
            guard allowed else { localState = .permissionRequired; return }
            let initial = try await store.read()
            try checkEntry()
            if memoryExit != nil || initial.exit != nil { try await finishExit() }
            try checkEntry()
            exitRequested = false
            let pendingMode = try await store.read().modeChange
            try checkEntry()
            if pendingMode != nil { try await sendMode() }
            try checkEntry()
            let pendingAttempt = try await store.read().attempt
            try checkEntry()
            if let attempt = pendingAttempt {
                entryPhase = .sent
                let result = try await resolve(attempt)
                if result == "succeeded" { try await refreshVisit(); entryState = "entry.st.success"; return }
                if result == "pending" {
                    try await synchronize()
                    try await commit(attempt); return
                }
            }
            try checkEntry()
            entryPhase = .waiting
            guard account()?.status == .active else { localState = .checkRequired; return }
            let review = account()?.review == true
            var body: [String: JSONValue] = [:]
            if !review {
                nfcStartedAt = clock.monotonic()
                let result = await nfc.read()
                try checkEntry()
                switch result {
                case .canceled: return
                case .failed: entryState = "entry.st.nfc_failed"; return
                case .sticker(let id): body["sticker_id"] = .string(id)
                }
            }
            try checkEntry(); guard !exitRequested else { return }
            try await synchronize()
            try checkEntry()
            entryPhase = .sent
            let prepared = try await call(review ? "checkin_prepare_review" : "checkin_prepare", body)
            stickerName = prepared["sticker_name"].string
            // 退出が別に要求されたときは、試みを送らず期限切れに任せる。
            guard !exitRequested else { return }
            guard let id = prepared["attempt_id"].string.flatMap(UUID.init(uuidString:)) else { throw ClientFailure.invalidResponse }
            try await store.update { $0.attempt = id }
            try await commit(id)
        } catch {
            if entryPhase == .canceled { clockPending = false; localState = .notJoined }
            else { fail(error, entry: true) }
        }
    }
    private func synchronize() async throws {
        localState = .offline; clockPending = true
        try await serverClock.synchronize(using: api, connection: connection); try check()
        clockPending = false
    }
    private func commit(_ id: UUID) async throws {
        let result = try await call("checkin_commit", ["attempt_id": .id(id)])
        guard !exitRequested else { return }
        try await store.update { $0.attempt = nil }
        if let started = nfcStartedAt {
            let remaining = Self.minimumNFCEntryTime - (clock.monotonic() - started)
            if remaining > 0 { try await sleep(remaining) }
        }
        try check()
        guard !exitRequested else { return }
        visitCount = Int(result["visit_count"].number ?? Double(visitCount))
        try await refreshVisit()
        entryState = "entry.st.success"
    }
    private func resolve(_ id: UUID) async throws -> String {
        do {
            let result = try await call("checkin_result", ["attempt_id": .id(id)])
            guard let state = result["state"].string else { throw ClientFailure.invalidResponse }
            if state != "pending" { try await store.update { $0.attempt = nil } }
            return state
        } catch let error as APIError where ["not_found", "attempt_expired", "version_conflict"].contains(error.word) {
            try await store.update { $0.attempt = nil }; return "expired"
        }
    }
    func resume() async {
        guard valid, !busy, !modeSending else { return }
        busy = true; defer { busy = false }
        retry?.cancel(); retry = nil
        observer?.stop(); observer = nil
        do {
            let initial = try await store.read()
            if memoryExit != nil || initial.exit != nil { try await finishExit() }
            if let attempt = try await store.read().attempt { _ = try await resolve(attempt) }
            if clockPending { try await synchronize() }
            try await refreshVisit()
            if try await store.read().modeChange != nil { try await sendMode() }
            let commands = CommandClient(api: api, intent: store, connection: connection, clock: serverClock)
            _ = try await commands.restore()
            retryDelay = DeviceRules.retryInitial
        } catch { fail(error) }
    }
    private func refreshVisit() async throws {
        let result = try await call("visit_get")
        lastVisit = result["visit"]
        let version = Int(result["mode_version"].number ?? 0)
        let preference = result["ghost_preference"].bool
        let saved = try await store.read()
        ghost = saved.modeChange == nil ? preference : saved.ghost
        if account()?.status == .active {
            let street = try await call("street_get")
            visitCount = Int(street["my_visit_count"].number ?? Double(visitCount))
        }
        if saved.modeChange != nil, let old = saved.visit,
           lastVisit["id"].string != old.uuidString.lowercased() || !lastVisit["is_writer"].bool {
            try await store.update { $0.modeChange = nil; $0.ghost = preference }
            ghost = preference; messageKey = "txt.common.failed"
        }
        try await store.update { record in
            record.modeVersion = version
            if record.modeChange == nil { record.ghost = preference }
        }
        observer?.stop(); observer = nil
        joined = lastVisit["state"].string == "active" && !exitRequested
        guard joined else {
            try await clearVisit(); localState = .notJoined; return
        }
        guard lastVisit["is_writer"].bool else {
            joined = false; try await clearVisit(); localState = .otherDevice; return
        }
        guard let id = lastVisit["id"].string.flatMap(UUID.init(uuidString:)), let expiry = ServerClock.date(lastVisit["expires_at"]) else { throw ClientFailure.invalidResponse }
        let seq = Int(lastVisit["last_seq"].number ?? 0)
        try await store.update { r in
            r.lastObservationNumber = r.visit == id ? max(r.lastObservationNumber ?? 0, seq) : seq
            r.visit = id
        }
        guard account()?.status == .active else { localState = .checkRequired; return }
        try await synchronize()
        guard !exitRequested else { return }
        let street = try await call("street_get")
        visitCount = Int(street["my_visit_count"].number ?? Double(visitCount))
        var hooks = LocationHooks()
        hooks.resume = { [weak self] in
            // 古い観測 worker の停止によるキャンセルを再開の通信へ引き継がない。
            let restart = Task { await self?.resume() }
            await restart.value
        }
        hooks.exitPending = { [weak self] id in
            guard let self else { return }
            self.memoryExit = .init(visit: id, reason: "outside"); self.exitRequested = true
            self.joined = false; self.localState = .exitPending; self.scheduleRetry()
        }
        hooks.notify = notify
        hooks.publicObservation = { [weak self] body in
            guard let self else { return false }
            do { try await self.sendMode(observation: body); return true }
            catch { self.fail(error); return false }
        }
        let observer = LocationObserver(visit: ObservedVisit(id: id, expiresAt: expiry, isWriter: true,
            ghost: lastVisit["ghost"].bool, modeVersion: version), api: api, serverClock: serverClock,
            connection: connection, store: store, source: source, clock: clock,
            review: account()?.review == true, hooks: hooks)
        self.observer = observer
        if saved.modeChange?.ghost == true { observer.setSwitchingToGhost(true) }
        await observer.start(automatic: automatic, clockReady: true)
        localState = observer.state
    }
    private func clearVisit() async throws {
        try await store.update { $0.visit = nil; $0.lastObservationNumber = nil; $0.unsentPresence = nil }
    }
    func exit(reason: String = "manual") async throws {
        guard valid else { throw ClientFailure.staleSession }
        if let id = observer?.visit.id { memoryExit = .init(visit: id, reason: reason) }
        exitRequested = true; nfc.cancel(); observer?.stop(); observer = nil
        joined = false; localState = .exiting
        do {
            let saved = try await store.read()
            if let id = saved.visit { memoryExit = .init(visit: id, reason: reason) }
            if memoryExit == nil && saved.attempt == nil {
                let response = try await call("visit_get")
                if response["visit"]["state"].string == "active", response["visit"]["is_writer"].bool,
                   let id = response["visit"]["id"].string.flatMap(UUID.init(uuidString:)) {
                    memoryExit = .init(visit: id, reason: reason)
                }
            }
            if let pending = memoryExit { try? await store.update { $0.exit = pending; $0.unsentPresence = nil } }
            try await finishExit()
        } catch { localState = .exitPending; scheduleRetry(); throw error }
    }
    private func finishExit() async throws {
        let saved = try await store.read()
        if let id = saved.attempt {
            do { _ = try await call("checkin_cancel", ["attempt_id": .id(id)]) }
            catch let error as APIError where error.word == "not_found" { }
        }
        if let pending = memoryExit ?? saved.exit {
            do { _ = try await call("visit_end", ["visit_id": .id(pending.visit), "reason": .string(pending.reason)]) }
            catch let error as APIError where ["wrong_writer", "not_found", "inactive_visit"].contains(error.word) { }
        }
        try await store.update { r in
            r.attempt = nil; r.visit = nil; r.exit = nil; r.modeChange = nil; r.lastObservationNumber = nil; r.unsentPresence = nil
        }
        memoryExit = nil; localState = .notJoined
    }
    func selectGhost(_ value: Bool) async {
        guard valid else { return }
        ghost = value; messageKey = nil
        do {
            let saved = try await store.read()
            let version = saved.modeVersion ?? 0
            try await store.update { r in
                r.ghost = value
            }
            // 送り途中の要求は上書きしない。答えの版を得てから最後の選びを送る。
            if modeSending { return }
            try await store.update { $0.modeChange = .init(ghost: value, request: UUID(), version: version) }
            localState = value ? .switchingToGhost : .switchingToPublic
            observer?.setSwitchingToGhost(value)
            try await sendMode()
        } catch { fail(error) }
    }
    private func sendMode(observation: [String: JSONValue]? = nil) async throws {
        guard !modeSending else { return }
        var saved = try await store.read()
        guard var change = saved.modeChange else { return }
        if saved.modeVersion == nil {
            let response = try await call("visit_get")
            guard let v = response["mode_version"].number else { throw ClientFailure.invalidResponse }
            change.version = Int(v)
            let updated = change
            try await store.update { $0.modeVersion = updated.version; $0.modeChange = updated }
        }
        if !change.ghost, saved.visit != nil, observation == nil {
            localState = .switchingToPublic; return
        }
        modeSending = true
        defer { modeSending = false }
        observer?.setSwitchingToGhost(change.ghost)
        var body = observation ?? [:]
        body["ghost"] = .bool(change.ghost); body["request_id"] = .id(change.request)
        body["mode_version"] = .number(Double(change.version))
        do {
            let response = try await call("presence_mode_set", body)
            let version = Int(response["mode_version"].number ?? 0)
            let preference = response["ghost_preference"].bool
            saved = try await store.read()
            let latest = saved.ghost
            try await store.update { r in
                r.modeVersion = version; r.unsentPresence = nil
                r.modeChange = latest == preference ? nil : .init(ghost: latest, request: UUID(), version: version)
            }
            observer?.acceptMode(ghost: preference, version: version, expires: ServerClock.date(response["visit"]["expires_at"]))
            localState = observer?.state ?? .notJoined
            modeSending = false
            if latest != preference { try await sendMode() }
        } catch let error as APIError where ["version_conflict", "wrong_writer", "inactive_visit"].contains(error.word) {
            try await store.update { $0.modeChange = nil }
            messageKey = "txt.common.failed"
            try await refreshVisit()
        } catch { throw error }
    }
    private func fail(_ error: any Error, entry: Bool = false) {
        guard valid else { return }
        if error as? ClientFailure == .staleSession { invalidate(); return }
        if error as? ClientFailure == .offline {
            localState = .offline
            if entry { entryState = "entry.st.network_failed" }
            scheduleRetry()
        } else {
            messageKey = (error as? APIError)?.word ?? "txt.common.failed"
            localState = .updateFailed
        }
    }
    private func scheduleRetry() {
        guard automatic, valid, retry == nil else { return }
        let delay = retryDelay; retryDelay = min(delay * 2, DeviceRules.retryMaximum)
        retry = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(delay))
                guard let self else { return }
                self.retry = nil
                let saved = try await self.store.read()
                if self.clockPending || self.memoryExit != nil || saved.exit != nil || saved.attempt != nil || saved.modeChange != nil || saved.visit != nil {
                    await self.resume()
                }
            } catch { }
        }
    }
}
