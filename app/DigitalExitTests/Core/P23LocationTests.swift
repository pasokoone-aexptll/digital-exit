import Foundation
import Testing
@testable import DigitalExit

@MainActor final class FakeLocationSource: LocationSource {
    var allowed = true
    var requests = 0
    var starts = 0
    var stops = 0
    var suspended = false
    var continuation: AsyncStream<LocationEvent>.Continuation?
    var initial: [LocationEvent] = []
    var waitsForPermission = false
    var permissionWaiter: CheckedContinuation<Bool, Never>?
    var permissionCancels = 0
    func requestPermission() async -> Bool {
        requests += 1
        if waitsForPermission { return await withCheckedContinuation { permissionWaiter = $0 } }
        return allowed
    }
    func cancelPermissionRequest() {
        permissionCancels += 1
        permissionWaiter?.resume(returning: false); permissionWaiter = nil
    }
    func updates(background: Bool) -> AsyncStream<LocationEvent> {
        starts += 1
        let (stream, continuation) = AsyncStream<LocationEvent>.makeStream()
        self.continuation = continuation
        initial.forEach { continuation.yield($0) }
        return stream
    }
    func suspend() { suspended = true }
    func stop() { stops += 1; continuation?.finish() }
}
actor LocationAPI: StreetCalling {
    let time: TestTime
    var calls: [(String, [String: JSONValue])] = []
    var error: (any Error)?
    var result = "accepted"
    var version = 1
    init(_ time: TestTime) { self.time = time }
    static let vertices = [GeoCoordinate(latitude: 35.70, longitude: 139.70), GeoCoordinate(latitude: 35.70, longitude: 139.74), GeoCoordinate(latitude: 35.75, longitude: 139.74), GeoCoordinate(latitude: 35.75, longitude: 139.70)]
    func configure(error: (any Error)? = nil, result: String = "accepted", version: Int = 1) { self.error = error; self.result = result; self.version = version }
    func observations() -> [[String: JSONValue]] { calls.filter { $0.0 == "visit_observe" }.map(\.1) }
    func call(_ operation: String, payload: [String: JSONValue]) async throws -> JSONValue {
        calls.append((operation, payload))
        if operation == "time" { return .object(["server_time": .string(iso(time.source.wall()))]) }
        if operation == "street_get" { return .object(["area_version": .number(Double(version)), "area": .array(Self.vertices.map { .object(["lat": .number($0.latitude), "lon": .number($0.longitude)]) })]) }
        if let error { throw error }
        return .object(["result": .string(result), "visit": .object(["expires_at": .string(iso(time.source.wall().addingTimeInterval(LocationRules.visitDuration)))])])
    }
    private func iso(_ date: Date) -> String { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f.string(from: date) }
}

@MainActor struct P23LocationTests {
    let inside = GeoCoordinate(latitude: 35.725, longitude: 139.72)
    func sample(_ time: TestTime, coordinate: GeoCoordinate? = nil, accuracy: Double = 5, age: Double = 0) -> LocationEvent {
        .sample(LocationSample(coordinate: coordinate ?? inside, measuredAt: time.source.wall().addingTimeInterval(-age), accuracy: accuracy))
    }
    func fixture(ghost: Bool = false, review: Bool = false, writer: Bool = true, hooks: LocationHooks = LocationHooks()) async throws -> (LocationObserver, LocationAPI, TestTime, IntentStore, FakeLocationSource) {
        let time = TestTime(), apiTime = time
        let api = LocationAPI(apiTime), source = FakeLocationSource()
        let store = try IntentStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), endpoint: URL(string: "https://example.invalid")!, sessionID: UUID())
        let observer = LocationObserver(visit: ObservedVisit(id: UUID(), expiresAt: Date(timeIntervalSince1970: LocationRules.visitDuration), isWriter: writer, ghost: ghost, modeVersion: 0), api: api, serverClock: ServerClock(source: time.source), connection: ConnectionState(), store: store, source: source, clock: time.source, review: review, hooks: hooks)
        await observer.start(automatic: false)
        return (observer, api, time, store, source)
    }
    @Test func classificationTable() {
        let polygon = [PlanePoint(x: 0,y: 0), PlanePoint(x: 100,y: 0), PlanePoint(x: 100,y: 100), PlanePoint(x: 0,y: 100)]
        for (point, accuracy, expected) in [(PlanePoint(x:50,y:50),49.0,LocationVerdict.inside),(.init(x:50,y:50),50,.uncertain),(.init(x:50,y:50),51,.uncertain),(.init(x:-10,y:50),9,.outside),(.init(x:-10,y:50),10,.uncertain),(.init(x:0,y:50),0,.uncertain),(.init(x:-10,y:-10),10,.outside)] {
            #expect(StreetArea.verdict(distance: StreetArea.signedDistance(point, polygon: polygon), accuracy: accuracy) == expected)
        }
    }
    @Test func outsideTimeTable() {
        var candidate = OutsideConfirmation()
        let epoch = Date(timeIntervalSince1970: 0)
        #expect({ !candidate.accept(.outside, at: epoch) }())
        #expect({ !candidate.accept(.outside, at: epoch.addingTimeInterval(LocationRules.outsideConfirmation - 1)) }())
        #expect({ candidate.accept(.outside, at: epoch.addingTimeInterval(LocationRules.outsideConfirmation)) }())
        #expect({ candidate.accept(.outside, at: epoch.addingTimeInterval(LocationRules.outsideReset)) }())
        #expect({ !candidate.accept(.outside, at: epoch.addingTimeInterval(LocationRules.outsideReset + 1)) }())
        #expect({ !candidate.accept(.uncertain, at: epoch.addingTimeInterval(LocationRules.outsideReset + 2)) }())
        #expect({ !candidate.accept(.inside, at: epoch.addingTimeInterval(LocationRules.outsideReset + 3)) }())
        #expect(candidate.first == nil)
    }
    @Test func gridAndProjectionOrigin() {
        #expect(PlanePoint(x: 0, y: -0.01).gridCenter == PlanePoint(x: LocationRules.grid/2, y: -LocationRules.grid/2))
        let origin = StreetProjection.project(.init(latitude: LocationRules.originLatitude, longitude: LocationRules.centralLongitude))
        #expect(abs(origin.x) < 0.000001 && abs(origin.y) < 0.000001)
    }
    @Test func invalidSamplesAndClockDrift() async throws {
        let (observer, api, time, _, _) = try await fixture()
        await observer.receive(sample(time, coordinate: .init(latitude: .nan, longitude: 0)))
        await observer.receive(sample(time, coordinate: .init(latitude: 91, longitude: 0)))
        await observer.receive(sample(time, coordinate: .init(latitude: 0, longitude: 181)))
        await observer.receive(sample(time, age: 1)) // 開始前
        time.advance(LocationRules.maximumAge + 1)
        await observer.receive(sample(time, age: LocationRules.maximumAge + 1))
        #expect(await api.observations().isEmpty)
        await observer.receive(sample(time))
        await observer.receive(sample(time, age: 1)) // 前に使った位置より古い
        #expect(await api.observations().count == 1)
        time.advance(LocationRules.pointInterval, wall: DeviceRules.clockDrift)
        await observer.receive(sample(time, coordinate: .init(latitude: 35.726, longitude: 139.72)))
        #expect(await api.observations().count == 1)
    }
    @Test func pointsIntervalsAndPayload() async throws {
        let (observer, api, time, store, _) = try await fixture()
        await observer.receive(sample(time, accuracy: LocationRules.pointAccuracy + 1))
        #expect(observer.currentPoint == nil)
        #expect(await api.observations().first?["point"] == nil)
        time.advance(1)
        await observer.receive(sample(time, accuracy: LocationRules.pointAccuracy))
        let first = observer.currentPoint
        #expect(first != nil)
        #expect(await api.observations().count == 1)
        time.advance(LocationRules.pointInterval - 1)
        await observer.deadline()
        #expect(await api.observations().count == 2)
        let payload = await api.observations().last!
        #expect(payload["lat"] == nil && payload["lon"] == nil)
        #expect(payload["accuracy_m"] == .number(LocationRules.pointAccuracy))
        #expect(try await store.read().unsentPresence == nil)
        time.advance(LocationRules.heartbeatInterval)
        await observer.receive(sample(time))
        #expect(observer.currentPoint == first)
        #expect(await api.observations().last?["point"] == nil)
    }
    @Test func delayedPointSurvivesOutsideCandidate() async throws {
        let (observer, api, time, _, _) = try await fixture()
        await observer.receive(sample(time))
        time.advance(1)
        await observer.receive(sample(time, coordinate: .init(latitude: 35.726, longitude: 139.72)))
        let point = observer.currentPoint!
        time.advance(1)
        await observer.receive(sample(time, coordinate: .init(latitude: 35.8, longitude: 139.72)))
        time.advance(LocationRules.pointInterval - 2)
        await observer.deadline()
        let last = await api.observations().last!
        #expect(last["verdict"] == .string("inside"))
        #expect(last["point"] == .object(["x": .number(point.x), "y": .number(point.y)]))
        #expect(last["observed_at"] == .string("1970-01-01T00:00:01.000Z"))
    }
    @Test func unsentPointRetriesAndSequencePersists() async throws {
        let (observer, api, time, store, _) = try await fixture()
        await api.configure(error: ClientFailure.offline)
        await observer.receive(sample(time))
        #expect(observer.state == .offline)
        let pending = try await store.read().unsentPresence
        #expect(pending != nil)
        #expect(try await store.read().lastObservationNumber == 1)
        await api.configure()
        time.advance(1)
        await observer.receive(sample(time))
        #expect(await api.observations().last?["point"] != nil)
        #expect(try await store.read().unsentPresence == nil)
        #expect(try await store.read().lastObservationNumber == 2)
        let data = try Data(contentsOf: store.file)
        let text = String(decoding: data, as: UTF8.self)
        #expect(!text.contains("latitude") && !text.contains("longitude"))
    }
    @Test func ghostHeartbeatAndSwitchSuppression() async throws {
        let (observer, api, time, _, _) = try await fixture(ghost: true)
        await observer.receive(sample(time))
        time.advance(LocationRules.heartbeatInterval - 1)
        await observer.receive(sample(time))
        #expect(await api.observations().count == 1)
        time.advance(1)
        await observer.receive(sample(time))
        #expect(await api.observations().count == 2)
        #expect(await api.observations().allSatisfy { $0["point"] == nil })
        observer.setSwitchingToGhost(true)
        time.advance(LocationRules.heartbeatInterval)
        await observer.receive(sample(time))
        #expect(await api.observations().count == 2)
    }
    @Test func noLocationExpiryAndPermission() async throws {
        let (observer, _, time, _, source) = try await fixture()
        time.advance(LocationRules.noLocation - 1); await observer.deadline()
        #expect(observer.state == .observing)
        time.advance(1); await observer.deadline()
        #expect(observer.state == .noLocation)
        await observer.receive(sample(time)); #expect(observer.state == .observing)
        await observer.receive(.permissionLost)
        #expect(observer.state == .permissionLost && source.suspended)
        time.advance(LocationRules.visitDuration); await observer.deadline()
        #expect(observer.state == .expired)
    }
    @Test func responseTable() async throws {
        for (word, expected) in [("wrong_writer", VisitLocationState.checkRequired), ("area_changed", .checkRequired), ("version_conflict", .checkRequired), ("inactive_visit", .checkRequired), ("membership_required", .checkRequired), ("unauthorized", .checkRequired), ("invalid_input", .updateFailed), ("stale_observation", .updateFailed)] {
            var resumes = 0
            let (observer, api, time, _, _) = try await fixture(hooks: LocationHooks(resume: { resumes += 1 }))
            await api.configure(error: APIError(word))
            await observer.receive(sample(time))
            #expect(observer.state == expected)
            #expect(resumes == (["wrong_writer", "area_changed", "version_conflict"].contains(word) ? 1 : 0))
        }
    }
    @Test func outsideOfflineAndNotificationHook() async throws {
        var notified: [String] = [], exits = 0
        let (observer, api, time, store, _) = try await fixture(hooks: LocationHooks(exitPending: { _ in exits += 1 }, notify: { notified.append($0) }))
        await api.configure(error: ClientFailure.offline)
        let outside = GeoCoordinate(latitude: 35.8, longitude: 139.72)
        await observer.receive(sample(time, coordinate: outside))
        time.advance(LocationRules.outsideConfirmation)
        await observer.receive(sample(time, coordinate: outside))
        #expect(observer.state == .exitPending && exits == 1)
        #expect(notified == ["txt.exit.notification"])
        #expect(try await store.read().exit?.reason == "outside")
        await observer.receive(sample(time))
        #expect(await api.observations().count == 1)
    }
    @Test func reviewUsesVertexMeanWithoutPhone() async throws {
        let (observer, api, time, _, source) = try await fixture(review: true)
        await observer.receive(sample(time, coordinate: .init(latitude: 0, longitude: 0)))
        #expect(await api.observations().isEmpty)
        await observer.deadline()
        let expected = StreetProjection.project(observer.area!.reviewCoordinate).gridCenter
        #expect(observer.currentPoint == expected)
        #expect(source.starts == 0)
        #expect(await api.observations().count == 1)
    }
    @Test func mapLocatorPermissionFreshnessAndTimeout() async {
        let time = TestTime(), source = FakeLocationSource()
        source.allowed = false
        #expect(await MapLocator(source: source, clock: time.source).locate() == .permissionRequired)
        source.allowed = true
        source.initial = [sample(time, age: LocationRules.locateAge + 1), sample(time, age: LocationRules.locateAge)]
        #expect(await MapLocator(source: source, clock: time.source).locate() == .located(inside))
        source.initial = []
        let locator = MapLocator(source: source, clock: time.source, sleep: { seconds in #expect(seconds == LocationRules.locateTimeout) })
        #expect(await locator.locate() == .failed)
        let starts = source.starts
        #expect(await locator.locate(reviewCoordinate: inside) == .located(inside))
        #expect(source.starts == starts)
    }
}

extension P23LocationTests {
    @Test func movementUsesUnroundedDistance() {
        let center = PlanePoint(x: 5, y: 5)
        #expect(PresencePoint.choose(current: center, position: .init(x: center.x + LocationRules.movement, y: center.y), accuracy: LocationRules.pointAccuracy) == center)
        #expect(PresencePoint.choose(current: center, position: .init(x: center.x + LocationRules.movement + 0.01, y: center.y), accuracy: LocationRules.pointAccuracy) != center)
        #expect(PresencePoint.choose(current: center, position: .init(x: 100, y: 100), accuracy: LocationRules.pointAccuracy + 1) == center)
        #expect(PresencePoint.choose(current: nil, position: center, accuracy: LocationRules.pointAccuracy + 1) == nil)
    }
    // 2026-12-01 ローカルの private.street_projection() / PostGIS による固定値。
    @Test func projectionMatchesPostGIS() {
        let north = StreetProjection.project(.init(latitude: 36.0090123310508, longitude: LocationRules.centralLongitude))
        let east = StreetProjection.project(.init(latitude: 35.9999994872899, longitude: 139.844424239378))
        #expect(abs(north.x) < 0.001 && abs(north.y - 1000) < 0.2)
        #expect(abs(east.y) < 0.001 && abs(east.x - 1000) < 0.2)
        for (lat, lon, x, y) in [(35.7295,139.7109,-11075.5080294693,-30003.8205784237), (35.725,139.72,-10252.8840641439,-30504.0528000653), (35.733,139.715,-10704.1471052442,-29615.9751203084)] {
            let p = StreetProjection.project(.init(latitude: lat, longitude: lon))
            #expect(abs(p.x-x) < 0.001 && abs(p.y-y) < 0.001)
        }
    }
}

struct P23IntegrationTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["P23_URL"] != nil)) @MainActor
    func realVisitAcceptsSwiftObservation() async throws {
        let env = ProcessInfo.processInfo.environment
        let config = BackendConfiguration(url: URL(string: env["P23_URL"]!)!, publicKey: env["P23_KEY"]!)
        let transport = HTTPTransport(configuration: config)
        let auth = try AuthSession(transport: transport, store: TestCredentials())
        try await auth.login(email: env["P23_EMAIL"]!, code: env["P23_CODE"]!)
        let credentials = try #require(await auth.current())
        let connection = ConnectionState()
        let api = StreetClient(transport: transport, auth: auth, connection: connection, sessionID: credentials.sessionID)
        let attempt = try await api.call("checkin_prepare", payload: ["sticker_id": .string(env["P23_STICKER"]!)])
        let result = try await api.call("checkin_commit", payload: ["attempt_id": attempt["attempt_id"]])
        let value = result["visit"]
        let visitID = try #require(value["id"].string.flatMap(UUID.init(uuidString:)))
        let expires = try #require(ServerClock.date(value["expires_at"]))
        let store = try IntentStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), endpoint: config.url, sessionID: credentials.sessionID)
        let observer = LocationObserver(visit: ObservedVisit(id: visitID, expiresAt: expires, isWriter: true, ghost: false, modeVersion: Int(result["mode_version"].number ?? 0)), api: api, serverClock: ServerClock(), connection: connection, store: store, source: FakeLocationSource())
        await observer.start(automatic: false)
        let area = try #require(observer.area)
        await observer.receive(.sample(LocationSample(coordinate: area.reviewCoordinate, measuredAt: Date(), accuracy: 0)))
        #expect(observer.state == .observing)
        #expect(observer.currentPoint != nil)
        #expect(try await store.read().unsentPresence == nil)
        let latest = try await api.call("visit_get")
        #expect(latest["visit"]["last_seq"].number == 1)
        _ = try await api.call("visit_end", payload: ["visit_id": .id(visitID), "reason": .string("manual")])
        observer.stop(); try await store.erase()
    }
}

extension P23LocationTests {
    @Test func acceptedIgnoredEnded() async throws {
        for result in ["accepted", "ignored", "ended"] {
            var notifications = 0
            let (observer, api, time, store, _) = try await fixture(hooks: LocationHooks(notify: { _ in notifications += 1 }))
            await api.configure(result: result)
            await observer.receive(sample(time))
            #expect(observer.state == (result == "ended" ? .ended : .observing))
            #expect((try await store.read().unsentPresence == nil) == (result == "accepted"))
            #expect(notifications == 0)
        }
        var notifications = 0
        let (observer, api, time, _, _) = try await fixture(hooks: LocationHooks(notify: { _ in notifications += 1 }))
        await api.configure(result: "ended")
        let coordinate = GeoCoordinate(latitude: 35.8, longitude: 139.72)
        await observer.receive(sample(time, coordinate: coordinate))
        time.advance(LocationRules.outsideConfirmation)
        await observer.receive(sample(time, coordinate: coordinate))
        #expect(observer.state == .ended && notifications == 1)
    }
    @Test func areaVersionRefreshesBeforeObservation() async throws {
        let (observer, api, time, _, _) = try await fixture()
        await api.configure(version: 2)
        await observer.receive(sample(time))
        #expect(observer.area?.version == 2)
        #expect(await api.observations().first?["area_version"] == .number(2))
    }
    @Test func maximumAgeAndEqualMeasurementAreUsable() async throws {
        let (observer, api, time, _, _) = try await fixture()
        time.advance(LocationRules.maximumAge)
        await observer.receive(sample(time, age: LocationRules.maximumAge))
        #expect(await api.observations().count == 1)
        time.advance(LocationRules.noLocation)
        await observer.deadline(); #expect(observer.state == .noLocation)
        await observer.receive(sample(time))
        #expect(observer.state == .observing)
        await observer.receive(sample(time))
        #expect(observer.state == .observing)
    }
    @Test func restartPreservesUnsentPointAndExitBlocksStart() async throws {
        let (observer, api, time, store, _) = try await fixture()
        await api.configure(error: ClientFailure.offline)
        await observer.receive(sample(time))
        let original = observer.currentPoint
        await observer.start(automatic: false)
        #expect(observer.currentPoint == original)
        await api.configure()
        time.advance(LocationRules.maximumAge + 1)
        await observer.receive(sample(time))
        #expect(await api.observations().last?["observed_at"] == .string("1970-01-01T00:02:01.000Z"))
        var record = try await store.read()
        record.exit = IntentRecord.Exit(visit: observer.visit.id, reason: "outside")
        try await store.replace(record)
        await observer.start(automatic: false)
        #expect(observer.state == .exitPending)
    }
    @Test func invalidAccuracyIsDiscardedWithoutChangingStateOrNoLocationDeadline() async throws {
        for ghost in [false, true] {
            for hasUsableLocation in [false, true] {
                let (observer, api, time, store, _) = try await fixture(ghost: ghost)
                if hasUsableLocation {
                    time.advance(LocationRules.noLocation / 2)
                    await observer.receive(sample(time))
                }
                let expectedState: VisitLocationState = ghost ? .ghost : .observing
                let callsBefore = await api.calls.count
                let pointBefore = observer.currentPoint
                let sequenceBefore = try await store.read().lastObservationNumber
                time.advance(LocationRules.noLocation - 1)
                for accuracy in [-1.0, Double.nan, Double.infinity, -Double.infinity] {
                    await observer.receive(sample(time, accuracy: accuracy))
                    #expect(observer.state == expectedState)
                    #expect(observer.currentPoint == pointBefore)
                    #expect(await api.calls.count == callsBefore)
                    #expect(try await store.read().lastObservationNumber == sequenceBefore)
                }
                await observer.deadline()
                #expect(observer.state == expectedState)
                time.advance(1)
                await observer.deadline()
                #expect(observer.state == .noLocation)
                for accuracy in [-1.0, Double.nan, Double.infinity, -Double.infinity] {
                    await observer.receive(sample(time, accuracy: accuracy))
                    #expect(observer.state == .noLocation)
                    #expect(await api.calls.count == callsBefore)
                }
                // 有限で非負の精度は、点の精度上限を超えても使える。
                await observer.receive(sample(time, accuracy: LocationRules.pointAccuracy + 1))
                #expect(observer.state == expectedState)
            }
        }
    }
    @Test func fakeSequenceRunsThroughProductionLoop() async throws {
        let (observer, api, time, _, source) = try await fixture()
        source.initial = [sample(time)]
        await observer.start()
        for _ in 0..<1000 {
            if await api.observations().count == 1 { break }
            await Task.yield()
        }
        #expect(await api.observations().count == 1)
        observer.stop()
    }
}

extension P23LocationTests {
    @Test func nonWriterDoesNotStart() async throws {
        let (observer, api, time, _, source) = try await fixture(writer: false)
        #expect(observer.state == .otherDevice)
        #expect(source.starts == 0)
        await observer.receive(sample(time))
        #expect(await api.calls.isEmpty)
    }
    @Test func permissionDescriptionAndStateKeys() throws {
        let description = Bundle.main.localizedInfoDictionary?["NSLocationWhenInUseUsageDescription"] as? String
        #expect(description != nil && description != "txt.plist.location_when_in_use")
        #expect(VisitLocationState.permissionRequired.messageKey == "txt.entry.location_denied")
        #expect(VisitLocationState.permissionLost.messageKey == "txt.state.location_lost")
        #expect(VisitLocationState.observing.messageKey == "txt.state.observing")
        #expect(MapLocator.Result.failed.messageKey == "txt.map.locate_failed")
    }
}
