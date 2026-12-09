import Foundation
import Testing
import Security
@testable import DigitalExit

final class TestCredentials: CredentialStore, @unchecked Sendable {
    private let lock = NSLock()
    private var value: LoginCredentials?
    func read() -> LoginCredentials? { lock.withLock { value } }
    func write(_ credentials: LoginCredentials) { lock.withLock { value = credentials } }
    func remove() { lock.withLock { value = nil } }
}

final class StubProtocol: URLProtocol, @unchecked Sendable {
    static let lock = NSLock()
    nonisolated(unsafe) static var handler: (@Sendable (URLRequest) throws -> (Int, JSONValue))?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        do {
            let action = Self.lock.withLock { Self.handler! }
            let (status, value) = try action(request)
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: try JSONEncoder().encode(value))
            client?.urlProtocolDidFinishLoading(self)
        } catch { client?.urlProtocol(self, didFailWithError: error) }
    }
    override func stopLoading() {}
}

final class TestTime: @unchecked Sendable {
    let lock = NSLock()
    private var tick: Double = 0
    private var wall: Double = 0
    var source: ClockSource { ClockSource(monotonic: { self.lock.withLock { self.tick } }, wall: { self.lock.withLock { Date(timeIntervalSince1970: self.wall) } }) }
    func advance(_ seconds: Double, wall extra: Double = 0) { lock.withLock { tick += seconds; wall += seconds + extra } }
}

actor FakeStreet: StreetCalling {
    var calls: [(String, [String: JSONValue])] = []
    var executeFails = false
    var completed = false
    var expired = false
    var canceled = false
    var until: Double = 1_000
    let time: TestTime
    var trips: [Double] = []
    init(time: TestTime = TestTime()) { self.time = time }
    func settings(fail: Bool = false, completed: Bool = false, expired: Bool = false) { executeFails = fail; self.completed = completed; self.expired = expired }
    func setTrips(_ values: [Double]) { trips = values }
    func call(_ operation: String, payload: [String: JSONValue]) async throws -> JSONValue {
        calls.append((operation, payload))
        switch operation {
        case "time":
            time.advance(trips.isEmpty ? 0 : trips.removeFirst())
            return .object(["server_time": .string("1970-01-01T00:00:00.000Z")])
        case "command_prepare": return .object(["id": .id(UUID()), "accept_until": .string("1970-01-01T00:16:40.000Z")])
        case "command_execute":
            if executeFails { throw ClientFailure.offline }
            return .object(["id": .id(UUID())])
        case "command_status": return .object(["completed": .bool(completed), "expired": .bool(expired), "canceled": .bool(canceled), "result": .object(["id": .string("same")])])
        case "command_cancel": return .object(["completed": .bool(false), "canceled": .bool(true)])
        default: return .object([:])
        }
    }
}

@Suite(.serialized) struct P19CoreTests {
    let endpoint = URL(string: "https://example.invalid")!
    func transport(_ handler: @escaping @Sendable (URLRequest) throws -> (Int, JSONValue)) -> HTTPTransport {
        StubProtocol.lock.withLock { StubProtocol.handler = handler }
        let c = HTTPTransport.sessionConfiguration(); c.protocolClasses = [StubProtocol.self]
        return HTTPTransport(configuration: BackendConfiguration(url: endpoint, publicKey: ""), session: URLSession(configuration: c))
    }
    func credential(expiry: Double = 10_000, review: Bool = false) -> LoginCredentials {
        LoginCredentials(accessToken: "", refreshToken: "", expiresAt: Date(timeIntervalSince1970: expiry), user: UUID(), sessionID: UUID(), review: review)
    }
    func intent() throws -> IntentStore {
        try IntentStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), endpoint: endpoint, sessionID: UUID())
    }
    func body(_ request: URLRequest) throws -> JSONValue {
        if let data = request.httpBody { return try JSONDecoder().decode(JSONValue.self, from: data) }
        let stream = request.httpBodyStream!; stream.open(); defer { stream.close() }
        var data = Data(); var buffer = [UInt8](repeating: 0, count: 1024)
        while stream.hasBytesAvailable { let n = stream.read(&buffer, maxLength: buffer.count); if n <= 0 { break }; data.append(contentsOf: buffer.prefix(n)) }
        return try JSONDecoder().decode(JSONValue.self, from: data)
    }
    @Test func errorWords() {
        for word in ["content_blocked", "future_word", String(repeating: "a", count: DeviceRules.errorWordLimit)] {
            #expect(APIError.response(status: 422, body: .object(["message": .string(word)])).word == word)
        }
        for word in ["", "Bad error", "x1", "a\n", String(repeating: "a", count: DeviceRules.errorWordLimit + 1)] {
            #expect(APIError.response(status: 500, body: .object(["message": .string(word)])).word == "request_failed")
        }
        #expect(APIError.response(status: 401, body: .null).word == "unauthorized")
    }
    @Test func cacheAndTimeout() {
        HTTPTransport.disableCaches()
        #expect(URLCache.shared.memoryCapacity == 0 && URLCache.shared.diskCapacity == 0)
        #expect(URLCache.shared.currentDiskUsage == 0 && URLCache.shared.currentMemoryUsage == 0)
        let c = HTTPTransport.sessionConfiguration()
        #expect(c.urlCache == nil && c.timeoutIntervalForResource == DeviceRules.timeout)
        #expect(c.timeoutIntervalForRequest == DeviceRules.timeout)
    }
    @Test @MainActor func envelopeAndOffline() async throws {
        let t = transport { request in
            #expect(request.url?.path == "/rest/v1/rpc/street_api")
            #expect(request.httpMethod == "POST")
            #expect(request.timeoutInterval == DeviceRules.timeout)
            #expect(try body(request) == .object(["operation": .string("time"), "payload": .object([:])]))
            throw URLError(.timedOut)
        }
        let auth = try AuthSession(transport: t, store: TestCredentials(), now: { Date(timeIntervalSince1970: 0) })
        try await auth.install(credential())
        let state = ConnectionState()
        let api = StreetClient(transport: t, auth: auth, connection: state, sessionID: await auth.current()!.sessionID)
        await #expect(throws: ClientFailure.offline) { try await api.call("time") }
        #expect(state.stateKey == "st.offline" && state.writeMessageKey == "txt.common.offline_write")
    }
    @Test func keychainRoundTripAndReview() async throws {
        let store = KeychainCredentials(service: UUID().uuidString, access: FakeKeychain())
        defer { try? store.remove() }
        let t = transport { _ in (200, .object([:])) }
        let auth = try AuthSession(transport: t, store: store)
        let ordinary = credential()
        try await auth.install(ordinary)
        #expect(try store.read() == ordinary)
        let review = credential(review: true)
        try await auth.install(review)
        #expect(try store.read() == nil)
        #expect(await auth.current() == review)
        try await auth.clear()
        #expect(await auth.current() == nil)
    }
    @Test func identityInvalidation() async throws {
        let t = transport { _ in (200, .object([:])) }
        let auth = try AuthSession(transport: t, store: TestCredentials(), now: { Date(timeIntervalSince1970: 0) })
        try await auth.install(credential())
        let old = try await auth.authorize()
        try await auth.install(credential())
        await #expect(throws: ClientFailure.staleSession) { try await auth.validate(old.generation) }
    }
    @Test func refreshSingleFlightAndBoundary() async throws {
        let old = credential(expiry: DeviceRules.refreshLead)
        let count = TestCounter()
        let t = transport { request in
            count.increment()
            #expect(request.url?.query == "grant_type=refresh_token")
            let claims = try JSONEncoder().encode(JSONValue.object(["session_id": .id(old.sessionID)]))
            let token = "e30." + claims.base64EncodedString().replacingOccurrences(of: "=", with: "") + ".x"
            return (200, .object(["access_token": .string(token), "refresh_token": .string(""), "expires_at": .number(10_000), "user": .object(["id": .id(old.user)])]))
        }
        let time = TestTime()
        let auth = try AuthSession(transport: t, store: TestCredentials(), now: time.source.wall)
        try await auth.install(old)
        _ = try await auth.authorize()
        #expect(count.value == 0)
        time.advance(1)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<10 { group.addTask { _ = try await auth.authorize() } }
            try await group.waitForAll()
        }
        #expect(count.value == 1)
    }
    @Test @MainActor func clockFastestAndDrift() async throws {
        let time = TestTime(); let api = FakeStreet(time: time); let clock = ServerClock(source: time.source)
        await api.setTrips([1, 0.2, DeviceRules.maximumRoundTrip + 1])
        try await clock.synchronize(using: api, connection: ConnectionState())
        #expect(await api.calls.count == DeviceRules.clockSamples)
        #expect(abs(try await clock.now().timeIntervalSince1970 - 3.1) < 0.001)
        time.advance(1, wall: DeviceRules.clockDrift)
        #expect(await clock.needsSynchronization())
        await #expect(throws: ClientFailure.offline) { try await clock.now() }
    }
    @Test @MainActor func clockFailureRetryAndReboot() async throws {
        let time = TestTime(); let api = FakeStreet(time: time); let clock = ServerClock(source: time.source); let state = ConnectionState()
        await api.setTrips(Array(repeating: DeviceRules.maximumRoundTrip + 1, count: DeviceRules.clockSamples))
        await #expect(throws: ClientFailure.offline) { try await clock.synchronize(using: api, connection: state) }
        #expect(state.offline)
        #expect(await clock.nextRetryDelay() == DeviceRules.retryInitial)
        #expect(await clock.nextRetryDelay() == DeviceRules.retryInitial * 2)
        #expect(await clock.nextRetryDelay() == DeviceRules.retryInitial * 4)
        #expect(await clock.nextRetryDelay() == DeviceRules.retryMaximum)
        try await clock.synchronize(using: api, connection: state)
        time.advance(-1)
        #expect(await clock.needsSynchronization())
    }
    @Test func intentAtomicIsolationAndProtection() async throws {
        let store = try intent(); var record = IntentRecord(); record.visit = UUID(); record.ghost = true
        try await store.replace(record)
        #expect(try await store.read() == record)
        let attrs = try FileManager.default.attributesOfItem(atPath: store.file.path)
        #expect(IntentStore.writeOptions.contains(.atomic))
        #expect(IntentStore.writeOptions.contains(.completeFileProtectionUntilFirstUserAuthentication))
        #if !targetEnvironment(simulator)
        #expect(attrs[.protectionKey] as? FileProtectionType == .completeUntilFirstUserAuthentication)
        #else
        _ = attrs
        #endif
        let other = try IntentStore(directory: store.file.deletingLastPathComponent(), endpoint: endpoint, sessionID: UUID())
        #expect(try await other.read() == IntentRecord())
        let data = try Data(contentsOf: store.file)
        #expect(!String(decoding: data, as: UTF8.self).contains("latitude"))
        try await store.erase()
        #expect(!FileManager.default.fileExists(atPath: store.file.path))
        await #expect(throws: ClientFailure.staleSession) { try await store.replace(record) }
    }
    @Test @MainActor func commandRetryRestoreAndOffline() async throws {
        let api = FakeStreet(); let store = try intent(); let state = ConnectionState(); let clock = ServerClock(source: api.time.source)
        try await clock.synchronize(using: api, connection: state)
        let commands = CommandClient(api: api, intent: store, connection: state, clock: clock)
        await api.settings(fail: true)
        await #expect(throws: ClientFailure.offline) { try await commands.submit(kind: .chatSend, body: [:]) }
        let saved = try await store.read().commands
        #expect(saved.count == 1)
        _ = try await commands.restore()
        #expect(await api.calls.filter { $0.0 == "command_execute" }.count == 1)
        await api.settings()
        _ = try await commands.submit(kind: .chatSend, body: [:])
        let sent = await api.calls.filter { $0.0 == "command_execute" }
        #expect(sent.count == 2 && sent[0].1 == sent[1].1)
        #expect(try await store.read().commands.isEmpty)
        state.offline = true
        let count = await api.calls.count
        await #expect(throws: ClientFailure.offline) { try await commands.submit(kind: .pinDelete, body: [:]) }
        #expect(await api.calls.count == count)
    }
    @Test @MainActor func expiredAndCompletedReceipts() async throws {
        let api = FakeStreet(); let store = try intent(); let state = ConnectionState(); let clock = ServerClock(source: api.time.source)
        try await clock.synchronize(using: api, connection: state)
        let commands = CommandClient(api: api, intent: store, connection: state, clock: clock)
        let old = PendingCommand(id: UUID(), kind: .pinDelete, body: [:], acceptUntil: Date(timeIntervalSince1970: -1))
        try await store.save(old)
        await api.settings(expired: true)
        _ = try await commands.submit(kind: .pinDelete, body: [:])
        #expect(await api.calls.filter { $0.0 == "command_prepare" }.count == 1)
        #expect(await api.calls.last?.1["id"] != .id(old.id))
        try await store.save(old)
        await api.settings(completed: true, expired: true)
        let result = try await commands.submit(kind: .pinDelete, body: [:])
        #expect(result["id"].string == "same")
        #expect(await api.calls.filter { $0.0 == "command_prepare" }.count == 1)
        #expect(try await store.read().commands.isEmpty)
    }
    @Test @MainActor func logoutOrderAndOfflinePreservation() async throws {
        let events = TestEvents()
        let t = transport { request in
            events.add("server")
            #expect(request.url?.query == "scope=local")
            return (200, .object([:]))
        }
        let store = TestCredentials(); let auth = try AuthSession(transport: t, store: store, now: { Date(timeIntervalSince1970: 0) })
        try await auth.install(credential())
        let intent = try intent(); try await intent.replace(IntentRecord())
        let state = ConnectionState(); state.offline = true
        let logout = LogoutCoordinator(auth: auth, intent: intent, connection: state, clock: ServerClock(), removePush: { events.add("push") }, exitVisit: { events.add("exit") })
        await #expect(throws: ClientFailure.offline) { try await logout.logout() }
        #expect(events.values.isEmpty && store.read() != nil)
        state.offline = false
        try await logout.logout()
        #expect(events.values == ["push", "exit", "server"])
        #expect(store.read() == nil && !FileManager.default.fileExists(atPath: intent.file.path))
    }
    @Test @MainActor func oldResponseIsDiscarded() async throws {
        let gate = DispatchSemaphore(value: 0); let started = TestCounter()
        let t = transport { _ in started.increment(); gate.wait(); return (200, .object([:])) }
        let auth = try AuthSession(transport: t, store: TestCredentials(), now: { Date(timeIntervalSince1970: 0) })
        let first = credential(); try await auth.install(first)
        let api = StreetClient(transport: t, auth: auth, connection: ConnectionState(), sessionID: first.sessionID)
        let task = Task { try await api.call("time") }
        while started.value == 0 { await Task.yield() }
        try await auth.install(credential())
        gate.signal()
        await #expect(throws: ClientFailure.staleSession) { try await task.value }
        await #expect(throws: ClientFailure.staleSession) { try await api.call("time") }
    }
    @Test @MainActor func payloadSizeRejectedBeforeNetwork() async throws {
        let t = transport { _ in Issue.record("上限を超えた入力は送らない"); return (200, .object([:])) }
        let auth = try AuthSession(transport: t, store: TestCredentials())
        let api = StreetClient(transport: t, auth: auth, connection: ConnectionState(), sessionID: UUID())
        await #expect(throws: APIError("invalid_input")) {
            try await api.call("time", payload: ["large": .string(String(repeating: "a", count: DeviceRules.payloadLimit))])
        }
    }
    @Test func authRequestShapes() async throws {
        let events = TestEvents()
        let t = transport { request in
            let value = try body(request)
            switch request.url!.path {
            case "/auth/v1/otp":
                #expect(value["create_user"].bool); events.add("otp")
            case "/auth/v1/user":
                #expect(request.httpMethod == "PUT"); events.add("change")
            case "/auth/v1/verify":
                #expect(value["type"].string == "email_change"); events.add("verify")
            default: Issue.record("契約にない呼び方")
            }
            return (200, .object([:]))
        }
        let auth = try AuthSession(transport: t, store: TestCredentials(), now: { Date(timeIntervalSince1970: 0) })
        try await auth.install(credential())
        try await auth.sendCode(email: "")
        try await auth.changeEmail("")
        try await auth.verifyEmailChange(email: "", code: "")
        #expect(events.values == ["otp", "change", "verify"])
    }
    @Test @MainActor func changedBodyAndCancellation() async throws {
        let api = FakeStreet(); let store = try intent(); let state = ConnectionState(); let clock = ServerClock(source: api.time.source)
        try await clock.synchronize(using: api, connection: state)
        let commands = CommandClient(api: api, intent: store, connection: state, clock: clock)
        await api.settings(fail: true)
        for value in ["a", "b"] {
            await #expect(throws: ClientFailure.offline) { try await commands.submit(kind: .chatSend, body: ["text": .string(value)]) }
        }
        let saved = try await store.read().commands
        #expect(saved.count == 2 && saved[0].id != saved[1].id)
        _ = try await commands.cancel(saved[0].id)
        #expect(try await store.read().commands.count == 1)
        await api.settings(completed: true)
        _ = try await commands.restore()
        #expect(try await store.read().commands.isEmpty)
    }
    @Test @MainActor func clockIntervalAndRoundTripBoundary() async throws {
        let time = TestTime(); let api = FakeStreet(time: time); let clock = ServerClock(source: time.source)
        await api.setTrips(Array(repeating: DeviceRules.maximumRoundTrip, count: DeviceRules.clockSamples))
        try await clock.synchronize(using: api, connection: ConnectionState())
        #expect(await !clock.needsSynchronization())
        time.advance(DeviceRules.clockInterval)
        #expect(await clock.needsSynchronization())
    }
    @Test(arguments: [false, true]) func signInStorageAndRequests(review: Bool) async throws {
        let expected = credential(review: review)
        let t = transport { request in
            let value = try body(request)
            if review {
                #expect(request.url?.path == "/auth/v1/token" && request.url?.query == "grant_type=password")
                #expect(value["password"].string != nil)
            } else {
                #expect(request.url?.path == "/auth/v1/verify" && value["type"].string == "email")
            }
            let claims = try JSONEncoder().encode(JSONValue.object(["session_id": .id(expected.sessionID)]))
            let token = "e30." + claims.base64EncodedString().replacingOccurrences(of: "=", with: "") + ".x"
            return (200, .object(["access_token": .string(token), "refresh_token": .string(""), "expires_at": .number(10_000), "user": .object(["id": .id(expected.user)])]))
        }
        let store = TestCredentials(); let auth = try AuthSession(transport: t, store: store)
        if review { try await auth.loginReview(email: "", password: "") }
        else { try await auth.login(email: "", code: "") }
        #expect(await auth.current()?.review == review)
        #expect((store.read() == nil) == review)
    }
    @Test @MainActor func clockRetryRecoversWithoutCommandReplay() async throws {
        let time = TestTime(); let api = FakeStreet(time: time); let clock = ServerClock(source: time.source)
        await api.setTrips(Array(repeating: DeviceRules.maximumRoundTrip + 1, count: DeviceRules.clockSamples))
        let waits = TestCounter()
        try await clock.waitUntilSynchronized(using: api, connection: ConnectionState(), sleep: { delay in
            #expect(delay == DeviceRules.retryInitial); waits.increment()
        })
        #expect(waits.value == 1)
        #expect(await api.calls.allSatisfy { $0.0 == "time" })
    }
    @Test func temporaryPhotosAreRemoved() throws {
        let photos = TemporaryPhotos(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        try FileManager.default.createDirectory(at: photos.directory, withIntermediateDirectories: true)
        let file = photos.directory.appendingPathComponent(UUID().uuidString)
        try Data().write(to: file)
        try photos.remove(file)
        #expect(!FileManager.default.fileExists(atPath: file.path))
        try Data().write(to: file)
        try photos.cleanup()
        #expect(!FileManager.default.fileExists(atPath: photos.directory.path))
    }
    @Test @MainActor func logoutStopsAtFailure() async throws {
        let t = transport { _ in Issue.record("サーバーのログアウトを呼ばない"); return (200, .object([:])) }
        let store = TestCredentials(); let auth = try AuthSession(transport: t, store: store, now: { Date(timeIntervalSince1970: 0) })
        try await auth.install(credential())
        let intent = try intent(); try await intent.replace(IntentRecord()); let state = ConnectionState()
        let logout = LogoutCoordinator(auth: auth, intent: intent, connection: state, clock: ServerClock(), removePush: {}, exitVisit: { throw ClientFailure.offline })
        await #expect(throws: ClientFailure.offline) { try await logout.logout() }
        #expect(state.offline && store.read() != nil && FileManager.default.fileExists(atPath: intent.file.path))
    }
}
final class TestCounter: @unchecked Sendable {
    let lock = NSLock(); private var n = 0
    func increment() { lock.withLock { n += 1 } }
    var value: Int { lock.withLock { n } }
}
final class TestEvents: @unchecked Sendable {
    let lock = NSLock(); private var events: [String] = []
    func add(_ event: String) { lock.withLock { events.append(event) } }
    var values: [String] { lock.withLock { events } }
}

struct P19IntegrationTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["P19_URL"] != nil)) @MainActor
    func localCodeLoginTimeAccessAndCommand() async throws {
        let env = ProcessInfo.processInfo.environment
        let config = BackendConfiguration(url: URL(string: env["P19_URL"]!)!, publicKey: env["P19_KEY"]!)
        let built = try BackendConfiguration()
        #expect(built.url == config.url)
        // 失敗時も公開キーをテストログへ展開しない。
        let keyMatches = built.publicKey == config.publicKey
        #expect(keyMatches)
        let transport = HTTPTransport(configuration: config)
        let store = KeychainCredentials(service: UUID().uuidString)
        defer { try? store.remove() }
        let auth = try AuthSession(transport: transport, store: store)
        try await auth.login(email: env["P19_EMAIL"]!, code: env["P19_CODE"]!)
        let credentials = try #require(await auth.current())
        let connection = ConnectionState()
        let api = StreetClient(transport: transport, auth: auth, connection: connection, sessionID: credentials.sessionID)
        let clock = ServerClock()
        try await clock.synchronize(using: api, connection: connection)
        #expect(try await clock.now().timeIntervalSinceNow.magnitude < DeviceRules.maximumRoundTrip)
        let access = try await api.call("account_access")
        #expect(access["status"].string == "active")
        let prepared = try await api.call("command_prepare", payload: ["kind": .string(CommandKind.inviteCreate.rawValue)])
        let id = try #require(prepared["id"].string)
        let status = try await api.call("command_status", payload: ["id": .string(id)])
        #expect(!status["completed"].bool)
        let canceled = try await api.call("command_cancel", payload: ["id": .string(id)])
        #expect(canceled["canceled"].bool)
        let intent = try IntentStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), endpoint: config.url, sessionID: credentials.sessionID)
        try await intent.replace(IntentRecord())
        let commands = CommandClient(api: api, intent: intent, connection: connection, clock: clock)
        let invitation = try await commands.submit(kind: .inviteCreate, body: [:])
        #expect(invitation["id"].string != nil)
        #expect(try await intent.read().commands.isEmpty)
        let logout = LogoutCoordinator(auth: auth, intent: intent, connection: connection, clock: clock, removePush: {}, exitVisit: {})
        try await logout.logout()
        #expect(try store.read() == nil)
    }
}

final class FakeKeychain: KeychainAccess, @unchecked Sendable {
    let lock = NSLock()
    private var data: Data?
    func read(_ query: [String: Any]) -> (OSStatus, Data?) { lock.withLock { (data == nil ? errSecItemNotFound : errSecSuccess, data) } }
    func update(_ query: [String: Any], attributes: [String: Any]) -> OSStatus {
        #expect(attributes[kSecAttrAccessible as String] as? String == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
        return lock.withLock { guard data != nil else { return errSecItemNotFound }; data = attributes[kSecValueData as String] as? Data; return errSecSuccess }
    }
    func add(_ query: [String: Any]) -> OSStatus {
        #expect(query[kSecAttrAccessible as String] as? String == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
        return lock.withLock { data = query[kSecValueData as String] as? Data; return errSecSuccess }
    }
    func delete(_ query: [String: Any]) -> OSStatus { lock.withLock { data = nil; return errSecSuccess } }
}
