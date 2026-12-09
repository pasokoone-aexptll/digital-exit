import Foundation
import CoreNFC
import Testing
@testable import DigitalExit

@MainActor final class FakeNFC: NFCReading {
    var result: NFCReadResult = .sticker("DX1-7K3Q9M2X4B8N1R5T")
    var reads = 0
    var waitsForRead = false
    var waiter: CheckedContinuation<NFCReadResult, Never>?
    var cancels = 0
    private(set) var completions: [Bool] = []
    func read() async -> NFCReadResult {
        reads += 1
        if waitsForRead { return await withCheckedContinuation { waiter = $0 } }
        return result
    }
    func cancel() { cancels += 1; waiter?.resume(returning: .canceled); waiter = nil }
    func complete(success: Bool) { completions.append(success) }
}
actor VisitAPI: StreetCalling {
    let time: TestTime
    let id = UUID(), attempt = UUID()
    var active = false, writer = true, ghost = false
    var modeVersion = 0, seq = 0, count = 0
    var attemptState = "pending"
    var failures: [String: APIError] = [:]
    var offline = false
    var calls: [(String, [String: JSONValue])] = []
    var modeWaiter: CheckedContinuation<Void, Never>?
    var holdMode = false
    var holdOperation: String?
    init(time: TestTime) { self.time = time }
    func setOffline(_ value: Bool) { offline = value }
    func setWriter(_ value: Bool) { writer = value }
    func setFailure(_ op: String, _ error: APIError?) { failures[op] = error }
    func setAttempt(_ value: String) { attemptState = value }
    func hold() { holdMode = true }
    func hold(_ operation: String) { holdOperation = operation }
    func release() { holdMode = false; holdOperation = nil; modeWaiter?.resume(); modeWaiter = nil }
    func bodies(_ op: String) -> [[String: JSONValue]] { calls.filter { $0.0 == op }.map(\.1) }
    func visit() -> JSONValue {
        .object(["id": .id(id), "state": .string(active ? "active" : "ended"), "is_writer": .bool(writer),
            "expires_at": .string(iso(time.source.wall().addingTimeInterval(LocationRules.visitDuration))),
            "last_seq": .number(Double(seq)), "ghost": .bool(ghost)])
    }
    func snapshot() -> JSONValue { .object(["visit": count == 0 ? .null : visit(), "ghost_preference": .bool(ghost), "mode_version": .number(Double(modeVersion))]) }
    func call(_ op: String, payload: [String: JSONValue]) async throws -> JSONValue {
        calls.append((op, payload))
        if holdOperation == op { await withCheckedContinuation { modeWaiter = $0 } }
        if offline { throw ClientFailure.offline }
        if let failure = failures[op] { throw failure }
        switch op {
        case "time": return .object(["server_time": .string(iso(time.source.wall()))])
        case "street_get": return .object(["area_version": .number(1), "my_visit_count": .number(Double(count)), "area": .array(LocationAPI.vertices.map { .object(["lat": .number($0.latitude), "lon": .number($0.longitude)]) })])
        case "visit_get": return snapshot()
        case "checkin_prepare", "checkin_prepare_review": return .object(["attempt_id": .id(attempt)])
        case "checkin_commit":
            if !active { count += 1 }; active = true; attemptState = "succeeded"
            return .object(["visit": visit(), "visit_count": .number(Double(count)), "entered": .bool(true)])
        case "checkin_result": return .object(["state": .string(attemptState), "visit": visit()])
        case "checkin_cancel": attemptState = "canceled"; active = false; return .object(["canceled": .bool(true), "visit": visit()])
        case "visit_end":
            guard writer else { throw APIError("wrong_writer") }; active = false
            return .object(["ended": .bool(true), "visit": visit()])
        case "presence_mode_set":
            if holdMode { await withCheckedContinuation { modeWaiter = $0 } }
            guard writer else { throw APIError("wrong_writer") }
            guard payload["mode_version"]?.number == Double(modeVersion) else { throw APIError("version_conflict") }
            ghost = payload["ghost"]?.bool ?? false; modeVersion += 1
            if let number = payload["seq"]?.number { seq = Int(number) }
            return snapshot()
        case "visit_observe":
            guard writer else { throw APIError("wrong_writer") }
            seq = Int(payload["seq"]?.number ?? 0)
            if payload["verdict"] == .string("outside") { active = false }
            return .object(["result": .string(active ? "accepted" : "ended"), "visit": visit()])
        case "command_status": return .object(["completed": .bool(false)])
        default: throw APIError("invalid_input")
        }
    }
    private func iso(_ date: Date) -> String { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f.string(from: date) }
}

@MainActor struct P24VisitTests {
    static func account(review: Bool = false, status: String = "active") -> AccountAccess {
        try! AccountAccess(.object(["status": .string(status), "consented": .bool(true), "operator": .bool(false),
            "review": .bool(review), "hidden_images": .array([]), "restricted_until": .null]))
    }
    func fixture(review: Bool = false, notify: @escaping @MainActor (String) -> Void = { _ in },
                 sleep: @escaping @Sendable (TimeInterval) async throws -> Void = { _ in }) throws -> (VisitCoordinator, VisitAPI, IntentStore, FakeLocationSource, FakeNFC, TestTime) {
        let time = TestTime(), source = FakeLocationSource(), nfc = FakeNFC()
        // API と時計は同じ TestTime を使う。
        let shared = VisitAPI(time: time)
        let store = try IntentStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), endpoint: URL(string: "https://example.invalid")!, sessionID: UUID())
        let coordinator = VisitCoordinator(api: shared, store: store, serverClock: ServerClock(source: time.source), connection: ConnectionState(), source: source, nfc: nfc, clock: time.source, automatic: false, account: { Self.account(review: review) }, notify: notify, sleep: sleep)
        return (coordinator, shared, store, source, nfc, time)
    }
    func position(_ time: TestTime, outside: Bool = false, accuracy: Double = 0) -> LocationEvent {
        .sample(.init(coordinate: .init(latitude: outside ? 35.8 : 35.725, longitude: 139.72), measuredAt: time.source.wall(), accuracy: accuracy))
    }
    @Test func exitClearsVisitIntentAndKeepsPreferenceVersionAndReceipts() async throws {
        let (c,_,store,_,_,time) = try fixture(); await c.enter(); await c.selectGhost(true); await c.selectGhost(false)
        let command = PendingCommand(id: UUID(), kind: .pinCreate, body: [:], acceptUntil: time.source.wall().addingTimeInterval(DeviceRules.timeout))
        try await store.save(command)
        let before = try await store.read()
        try await c.exit()
        let after = try await store.read()
        #expect(after.attempt == nil && after.visit == nil && after.exit == nil && after.modeChange == nil)
        #expect(after.lastObservationNumber == nil && after.unsentPresence == nil)
        #expect(after.ghost == before.ghost && after.modeVersion == before.modeVersion)
        #expect(after.commands == [command])
    }
    @Test func nativeNFCCancelAndTimeout() {
        let canceled = NFCReaderError(.readerSessionInvalidationErrorUserCanceled)
        let timeout = NFCReaderError(.readerSessionInvalidationErrorSessionTimeout)
        #expect(PhoneNFCReader.result(for: canceled) == .canceled)
        #expect(PhoneNFCReader.result(for: timeout) == .failed)
    }
    @Test func ndefShape() {
        let payload = Data([2,101,110]) + Data("DX1-7K3Q9M2X4B8N1R5T".utf8)
        let good = StickerRecord(wellKnown: true, type: Data([84]), payload: payload)
        #expect(StickerRecord.identifier([good]) == "DX1-7K3Q9M2X4B8N1R5T")
        #expect(StickerRecord.identifier([]) == nil)
        #expect(StickerRecord.identifier([good,good]) == nil)
        let invalid: [(Bool, Data, Data)] = [(false,Data([84]),payload),(true,Data([85]),payload),
            (true,Data([84]),Data([0x82,101,110])+payload.dropFirst(3)),
            (true,Data([84]),Data([2,106,97])+payload.dropFirst(3)),
            (true,Data([84]),Data([2,101,110])+Data("DX1-7k3Q9M2X4B8N1R5T".utf8)),
            (true,Data([84]),payload+Data([65])),(true,Data([84]),Data(payload.dropLast()))]
        for (known, type, bytes) in invalid {
            #expect(StickerRecord.identifier([.init(wellKnown: known, type: type, payload: bytes)]) == nil)
        }
    }
    @Test func deniedPermissionIncludingReview() async throws {
        for review in [false,true] {
            let (c,api,_,source,nfc,_) = try fixture(review: review); source.allowed = false
            await c.enter()
            #expect(c.state == .permissionRequired && source.requests == 1 && nfc.reads == 0)
            #expect(await api.bodies("checkin_prepare").isEmpty)
            #expect(await api.bodies("checkin_prepare_review").isEmpty)
        }
    }
    @Test func canceledAndFailedNFC() async throws {
        for result in [NFCReadResult.canceled,.failed] {
            let (c,api,_,_,nfc,_) = try fixture(); nfc.result = result
            await c.enter()
            #expect(c.entryState == (result == .failed ? "entry.st.nfc_failed" : nil))
            #expect(await api.bodies("checkin_prepare").isEmpty)
        }
    }
    @Test func entryAndReviewUseExpectedPrepare() async throws {
        for review in [false,true] {
            let (c,api,store,source,nfc,_) = try fixture(review: review)
            await c.enter()
            #expect(c.showsJoined && c.visitCount == 1 && c.entryState == "entry.st.success")
            #expect(source.requests == 1 && nfc.reads == (review ? 0 : 1))
            #expect(await api.bodies(review ? "checkin_prepare_review" : "checkin_prepare").count == 1)
            #expect(try await store.read().attempt == nil)
            #expect(c.observer != nil)
        }
    }
    @Test func clockFailureDoesNotEnterOrObserve() async throws {
        let (c,api,_,source,nfc,_) = try fixture()
        await api.setOffline(true); await c.enter()
        #expect(nfc.reads == 1 && c.entryState == "entry.st.network_failed")
        #expect(c.state == .offline && source.starts == 0 && c.observer == nil)
        #expect(await api.bodies("checkin_prepare").isEmpty)
    }
    @Test func pendingAttemptResumesWithoutNFC() async throws {
        let (c,api,store,_,nfc,_) = try fixture()
        await api.setFailure("checkin_commit", APIError("request_failed")); await c.enter()
        let attempt = try #require(await store.read().attempt)
        await api.setFailure("checkin_commit", nil)
        await c.resume()
        #expect(try await store.read().attempt == attempt)
        #expect(await api.bodies("checkin_commit").count == 1)
        await c.enter()
        #expect(nfc.reads == 1 && c.visitCount == 1)
        #expect(await api.bodies("checkin_commit").count == 2)
    }
    @Test func expiredAttemptIsDiscarded() async throws {
        let (c,api,store,_,_,_) = try fixture()
        let id = UUID(); try await store.update { $0.attempt = id }
        await api.setAttempt("expired"); await c.resume()
        #expect(try await store.read().attempt == nil)
        #expect(c.state == .notJoined)
    }
    @Test func offlineExitRestoresOnReopen() async throws {
        let (c,api,store,_,_,time) = try fixture(); await c.enter()
        await api.setOffline(true)
        await #expect(throws: ClientFailure.offline) { try await c.exit() }
        #expect(!c.showsJoined && c.state == .exitPending)
        #expect(try await store.read().exit?.reason == "manual")
        c.invalidate(); await api.setOffline(false)
        let reopened = VisitCoordinator(api: api, store: store, serverClock: ServerClock(source: time.source), connection: ConnectionState(), source: FakeLocationSource(), nfc: FakeNFC(), clock: time.source, automatic: false, account: { Self.account() })
        await reopened.resume()
        #expect(reopened.state == .notJoined)
        #expect(try await store.read().exit == nil)
        #expect(await api.bodies("visit_end").count == 2)
    }
    @Test func outsideNotificationOnlineAndOffline() async throws {
        for offline in [false,true] {
            var notifications: [String] = []
            let (c,api,store,_,_,time) = try fixture(notify: { notifications.append($0) }); await c.enter()
            let observer = try #require(c.observer)
            await api.setOffline(offline)
            await observer.receive(position(time, outside: true))
            time.advance(LocationRules.outsideConfirmation)
            await observer.receive(position(time, outside: true))
            #expect(!c.showsJoined && notifications == ["txt.exit.notification"])
            if offline {
                #expect(try await store.read().exit?.reason == "outside")
                await api.setOffline(false); await c.resume()
                #expect(await api.bodies("visit_end").last?["reason"] == .string("outside"))
            }
        }
    }
    @Test func wrongWriterResumesToOtherDevice() async throws {
        let (c,api,store,_,_,time) = try fixture(); await c.enter()
        await api.setWriter(false)
        await c.observer?.receive(position(time))
        #expect(c.state == .otherDevice && !c.showsJoined)
        #expect(try await store.read().visit == nil)
    }
    @Test func ghostImmediatePublicWaitsForPreciseInside() async throws {
        let (c,api,store,_,_,time) = try fixture(); await c.enter()
        await c.selectGhost(true)
        #expect(await api.bodies("presence_mode_set").count == 1)
        #expect(c.state == .ghost)
        await c.selectGhost(false)
        #expect(c.state == .switchingToPublic && !c.ghost)
        await c.observer?.receive(position(time, accuracy: LocationRules.pointAccuracy + 1))
        #expect(await api.bodies("presence_mode_set").count == 1)
        #expect(await api.bodies("visit_observe").last?["point"] == nil)
        await c.observer?.receive(position(time))
        let body = try #require(await api.bodies("presence_mode_set").last)
        #expect(body["point"] != nil && body["verdict"] == .string("inside"))
        #expect(body["lat"] == nil && body["lon"] == nil)
        #expect(c.state == .observing && c.ghost == false)
        #expect(try await store.read().modeChange == nil)
    }
    @Test func unjoinedGhostPreferenceAndUnsentReplacement() async throws {
        let (c,api,store,_,_,_) = try fixture()
        await c.selectGhost(true)
        #expect(c.ghost && c.state == .notJoined)
        await c.enter(); #expect(c.state == .ghost)
        await c.selectGhost(false) // 位置を待っている、未送信の選び
        await c.selectGhost(true)
        #expect(c.ghost && c.state == .ghost)
        #expect(try await store.read().modeChange == nil)
        #expect(await api.bodies("presence_mode_set").allSatisfy { $0["ghost"] == .bool(true) })
    }
    @Test func inFlightSelectionWaitsForReturnedVersion() async throws {
        let (c,api,_,_,_,_) = try fixture()
        await api.hold()
        let first = Task { await c.selectGhost(true) }
        while await api.bodies("presence_mode_set").isEmpty { await Task.yield() }
        await c.selectGhost(false)
        #expect(await api.bodies("presence_mode_set").count == 1)
        await api.release(); await first.value
        let bodies = await api.bodies("presence_mode_set")
        #expect(bodies.count == 2 && bodies[1]["mode_version"] == .number(1))
        #expect(bodies[0]["request_id"] != bodies[1]["request_id"])
        #expect(!c.ghost)
    }
    @Test func modeOfflineKeepsIDAndRestores() async throws {
        let (c,api,store,_,_,_) = try fixture(); await c.resume()
        await api.setOffline(true); await c.selectGhost(true)
        let change = try #require(await store.read().modeChange)
        #expect(c.state == .offline)
        await api.setOffline(false); await c.resume()
        #expect(await api.bodies("presence_mode_set").last?["request_id"] == .id(change.request))
        #expect(try await store.read().modeChange == nil)
    }
    @Test func modeConflictDiscardsChoice() async throws {
        let (c,api,store,_,_,_) = try fixture(); await c.enter()
        await api.setFailure("presence_mode_set", APIError("version_conflict"))
        await c.selectGhost(true)
        #expect(!c.ghost && c.messageKey == "txt.common.failed")
        #expect(try await store.read().modeChange == nil)
    }
    @Test func logoutWriterOnly() async throws {
        for writer in [false,true] {
            let (c,api,_,_,_,_) = try fixture(); await c.enter()
            await api.setWriter(writer); await c.resume()
            try await c.exit(reason: "logout")
            #expect(await api.bodies("visit_end").count == (writer ? 1 : 0))
            #expect((await api.snapshot())["visit"]["state"] == .string(writer ? "ended" : "active"))
        }
    }
    @Test func commandsOnlyCheckedAndNoRawPositionStored() async throws {
        let (c,api,store,_,_,time) = try fixture()
        let command = PendingCommand(id: UUID(), kind: .pinCreate, body: [:], acceptUntil: time.source.wall().addingTimeInterval(DeviceRules.timeout))
        try await store.save(command); await c.enter(); await c.observer?.receive(position(time)); await c.resume()
        #expect(await api.bodies("command_status").count == 1)
        #expect(await api.bodies("command_execute").isEmpty)
        let bytes = try String(contentsOf: store.file, encoding: .utf8)
        for key in ["latitude","longitude","coordinate","lat","lon"] { #expect(!bytes.contains("\"" + key + "\"")) }
    }
    @Test func restartRestoresModeAndAttempt() async throws {
        let (c,api,store,_,_,time) = try fixture(); await c.enter()
        await api.setOffline(true); await c.selectGhost(true)
        let change = try #require(await store.read().modeChange)
        c.invalidate(); await api.setOffline(false)
        let source = FakeLocationSource(), nfc = FakeNFC()
        let reopened = VisitCoordinator(api: api, store: store, serverClock: ServerClock(source: time.source), connection: ConnectionState(), source: source, nfc: nfc, clock: time.source, automatic: false, account: { Self.account() })
        await reopened.resume()
        #expect(reopened.state == .ghost && reopened.ghost)
        #expect(await api.bodies("presence_mode_set").last?["request_id"] == .id(change.request))
        let attempt = UUID(); try await store.update { $0.attempt = attempt }
        await api.setAttempt("succeeded"); await reopened.resume()
        #expect(nfc.reads == 0 && reopened.visitCount == 1)
        #expect(try await store.read().attempt == nil)
    }
    @Test func consentRequiredDoesNotObserveButCanExit() async throws {
        let (c,api,store,_,_,time) = try fixture(); await c.enter(); c.invalidate()
        let source = FakeLocationSource()
        let reopened = VisitCoordinator(api: api, store: store, serverClock: ServerClock(source: time.source), connection: ConnectionState(), source: source, nfc: FakeNFC(), clock: time.source, automatic: false, account: { Self.account(status: "consent_required") })
        await reopened.resume()
        #expect(reopened.state == .checkRequired && reopened.observer == nil && source.starts == 0)
        try await reopened.exit(); #expect(reopened.state == .notJoined)
    }
    @Test func modeOfflineDuringVisitShowsOfflineAndPreservesIntent() async throws {
        let (c,api,store,_,_,_) = try fixture(); await c.enter()
        await api.setOffline(true); await c.selectGhost(true)
        #expect(c.state == .offline && c.ghost)
        #expect(try await store.read().modeChange?.ghost == true)
        await api.setOffline(false); await c.resume(); #expect(c.state == .ghost)
    }
    @Test func exitIntentSurvivesWriteFailureInMemory() async throws {
        let (c,api,store,_,_,_) = try fixture(); await c.enter()
        let directory = store.file.deletingLastPathComponent()
        try FileManager.default.removeItem(at: directory)
        try Data().write(to: directory)
        await api.setOffline(true)
        await #expect(throws: ClientFailure.offline) { try await c.exit() }
        #expect(!c.showsJoined && c.state == .exitPending)
        try FileManager.default.removeItem(at: directory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        await api.setOffline(false); await c.resume()
        #expect(c.state == .notJoined)
        #expect(await api.bodies("visit_end").count == 2)
    }
    @Test func duplicateEntryAndCancelBeforePrepareReply() async throws {
        let (c,api,store,_,nfc,_) = try fixture()
        await api.hold("checkin_prepare")
        let first = Task { await c.enter() }
        while await api.bodies("checkin_prepare").isEmpty { await Task.yield() }
        await c.enter(); #expect(nfc.reads == 1)
        try await c.exit()
        await api.release(); await first.value
        #expect(!c.showsJoined && c.entryState == nil)
        #expect(try await store.read().attempt == nil)
        #expect(await api.bodies("checkin_commit").isEmpty)
        #expect(await api.bodies("checkin_cancel").isEmpty)
    }
    @Test func publicSwitchDoesNotHideOutsideEnd() async throws {
        let (c,_,_,_,_,time) = try fixture(); await c.enter(); await c.selectGhost(true); await c.selectGhost(false)
        await c.observer?.receive(position(time, outside: true))
        time.advance(LocationRules.outsideConfirmation)
        await c.observer?.receive(position(time, outside: true))
        #expect(c.state == .ended && !c.showsJoined)
    }
    @Test func liveWorkerCanResumeAfterWrongWriter() async throws {
        let time = TestTime(), api = VisitAPI(time: TestTime()), source = FakeLocationSource()
        let store = try IntentStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), endpoint: URL(string: "https://example.invalid")!, sessionID: UUID())
        let c = VisitCoordinator(api: api, store: store, serverClock: ServerClock(source: time.source), connection: ConnectionState(), source: source, nfc: FakeNFC(), clock: time.source, account: { Self.account() })
        await c.enter(); await api.setWriter(false)
        source.continuation?.yield(position(time))
        for _ in 0..<1000 { if c.state == .otherDevice { break }; await Task.yield() }
        #expect(c.state == .otherDevice); c.invalidate()
    }
    @Test func invalidationStopsFurtherWork() async throws {
        let (c,api,_,_,nfc,_) = try fixture(); c.invalidate(); await c.enter(); await c.resume(); await c.selectGhost(true)
        #expect(nfc.reads == 0 && !c.showsJoined)
        #expect(await api.bodies("visit_get").isEmpty)
    }
}

actor SwitchableVisitAPI: StreetCalling {
    let base: StreetClient
    var offline = false
    init(_ base: StreetClient) { self.base = base }
    func setOffline(_ value: Bool) { offline = value }
    func call(_ operation: String, payload: [String: JSONValue]) async throws -> JSONValue {
        if offline { throw ClientFailure.offline }
        return try await base.call(operation, payload: payload)
    }
}
struct P24IntegrationTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["P24_URL"] != nil)) @MainActor
    func entryObserveGhostPublicExitOfflineAndWrongWriter() async throws {
        let env = ProcessInfo.processInfo.environment
        let config = BackendConfiguration(url: URL(string: env["P24_URL"]!)!, publicKey: env["P24_KEY"]!)
        let transport = HTTPTransport(configuration: config)
        let auth = try AuthSession(transport: transport, store: TestCredentials())
        let auth2 = try AuthSession(transport: transport, store: TestCredentials())
        let first = try JSONDecoder().decode(JSONValue.self, from: Data(env["P24_FIRST"]!.utf8))
        let second = try JSONDecoder().decode(JSONValue.self, from: Data(env["P24_SECOND"]!.utf8))
        try await auth.install(LoginCredentials.parse(first, review: false))
        try await auth2.install(LoginCredentials.parse(second, review: false))
        let credentials = try #require(await auth.current()), credentials2 = try #require(await auth2.current())
        let connection = ConnectionState()
        let base = StreetClient(transport: transport, auth: auth, connection: connection, sessionID: credentials.sessionID)
        let api = SwitchableVisitAPI(base)
        let other = StreetClient(transport: transport, auth: auth2, connection: ConnectionState(), sessionID: credentials2.sessionID)
        let store = try IntentStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), endpoint: config.url, sessionID: credentials.sessionID)
        let nfc = FakeNFC(); nfc.result = .sticker(env["P24_STICKER"]!)
        let c = VisitCoordinator(api: api, store: store, serverClock: ServerClock(), connection: connection,
            source: FakeLocationSource(), nfc: nfc, automatic: false, account: { P24VisitTests.account() })
        await c.enter(); #expect(c.showsJoined && c.visitCount == 1)
        let observer = try #require(c.observer), area = try #require(observer.area)
        await observer.receive(.sample(.init(coordinate: area.reviewCoordinate, measuredAt: Date(), accuracy: 0)))
        #expect((try await base.call("visit_get"))["visit"]["last_seq"].number == 1)
        await c.selectGhost(true); #expect(c.state == .ghost)
        await c.selectGhost(false); #expect(c.state == .switchingToPublic)
        await c.observer?.receive(.sample(.init(coordinate: area.reviewCoordinate, measuredAt: Date(), accuracy: 0)))
        #expect(c.state == .observing)
        #expect((try await base.call("visit_get"))["ghost_preference"] == .bool(false))
        try await c.exit(); #expect(c.state == .notJoined)
        await c.enter(); #expect(c.visitCount == 2)
        await api.setOffline(true)
        await #expect(throws: ClientFailure.offline) { try await c.exit() }
        #expect(c.state == .exitPending && !c.showsJoined)
        await api.setOffline(false); await c.resume()
        #expect((try await base.call("visit_get"))["visit"]["state"] != .string("active"))
        await c.enter()
        let prepared = try await other.call("checkin_prepare", payload: ["sticker_id": .string(env["P24_STICKER"]!)])
        let transferred = try await other.call("checkin_commit", payload: ["attempt_id": prepared["attempt_id"]])
        await c.observer?.receive(.sample(.init(coordinate: area.reviewCoordinate, measuredAt: Date(), accuracy: 0)))
        #expect(c.state == .otherDevice)
        try await c.exit(reason: "logout")
        #expect((try await other.call("visit_get"))["visit"]["state"] == .string("active"))
        _ = try await other.call("visit_end", payload: ["visit_id": transferred["visit"]["id"], "reason": .string("manual")])
        c.invalidate(); try await store.erase()
    }
}
