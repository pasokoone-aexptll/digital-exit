import Foundation
import Testing
@testable import DigitalExit

actor AccountServer: StreetCalling {
    var value: JSONValue
    var failure: ClientFailure?
    var calls = 0
    init(_ value: JSONValue) { self.value = value }
    func set(_ value: JSONValue) { self.value = value }
    func fail(_ failure: ClientFailure?) { self.failure = failure }
    func call(_ operation: String, payload: [String: JSONValue]) async throws -> JSONValue {
        #expect(operation == "account_access" && payload.isEmpty)
        calls += 1
        if let failure { throw failure }
        return value
    }
}

actor WelcomeSleeper {
    var continuation: CheckedContinuation<Void, Never>?
    var duration: TimeInterval?
    func sleep(_ duration: TimeInterval) async {
        self.duration = duration
        await withCheckedContinuation { continuation = $0 }
    }
    func finish() { continuation?.resume(); continuation = nil }
}

@Suite(.serialized) @MainActor struct P20AccountTests {
    nonisolated static func value(_ status: String, consented: Bool = true, missing: [String] = []) -> JSONValue {
        .object(["status": .string(status), "consented": .bool(consented), "missing": .array(missing.map(JSONValue.string)), "operator": .bool(true), "review": .bool(true), "hidden_images": .array([.string("avatar"), .string("street_icon")]), "restricted_until": .string("2030-01-01T00:00:00.000Z")])
    }
    func auth() async throws -> AuthSession {
        let auth = try AuthSession(transport: HTTPTransport(configuration: BackendConfiguration(url: URL(string: "https://example.invalid")!, publicKey: "")), store: TestCredentials())
        try await auth.install(LoginCredentials(accessToken: "", refreshToken: "", expiresAt: .distantFuture, user: UUID(), sessionID: UUID(), review: true))
        return auth
    }
    static var rows: [(String, Bool, [String], AccountRouter.Destination)] {
        var rows: [(String, Bool, [String], AccountRouter.Destination)] = []
        for consent in [false, true] {
            rows += [("unregistered", consent, [], consent ? .invite_scan : .consent), ("consent_required", consent, [], .consent), ("active", consent, [], .home), ("suspended", consent, [], .blocked_access), ("withdrawn", consent, [], .blocked_access)]
            for mask in 1..<8 {
                let missing = ["name", "avatar", "street_icon"].enumerated().filter { mask & (1 << $0.offset) != 0 }.map(\.element)
                let destination: AccountRouter.Destination = missing[0] == "name" ? .setup_name : missing[0] == "avatar" ? .setup_avatar : .setup_icon
                rows.append(("setup_required", consent, missing, destination))
            }
        }
        return rows
    }
    @Test func routingTableAndRestart() async throws {
        // 全24組。各回で新しいルーターを作り、端末に途中の段を保存しないことも確認。
        for (status, consented, missing, expected) in Self.rows {
            let auth = try await auth(); let api = AccountServer(Self.value(status, consented: consented, missing: missing))
            let router = AccountRouter(auth: auth, connection: ConnectionState(), makeAPI: { _ in api })
            #expect(router.destination == .launch)
            await router.start()
            #expect(router.destination == expected)
            #expect(router.account?.missing.map(\.rawValue) == missing)
            #expect(router.account?.isOperator == true && router.account?.review == true)
            #expect(router.account?.hiddenImages == [.avatar, .street_icon])
            #expect(router.account?.restrictedUntil != nil)
        }
    }
    @Test func noLoginAndOfflineRetry() async throws {
        let auth = try await auth(); try await auth.clear()
        let api = AccountServer(Self.value("active")); let router = AccountRouter(auth: auth, connection: ConnectionState(), makeAPI: { _ in api })
        await router.start(); #expect(router.destination == .welcome); #expect(await api.calls == 0)
        try await auth.install(LoginCredentials(accessToken: "", refreshToken: "", expiresAt: .distantFuture, user: UUID(), sessionID: UUID(), review: true))
        await api.fail(.offline); await router.refresh()
        #expect(router.destination == .launch && router.stateKey == "st.offline")
        await api.fail(nil); await router.foreground()
        #expect(router.destination == .home && router.stateKey == nil)
    }
    @Test func triggersAndPolicyChanges() async throws {
        let auth = try await auth(); let connection = ConnectionState(); let api = AccountServer(Self.value("active"))
        let router = AccountRouter(auth: auth, connection: connection, makeAPI: { _ in api }); await router.start()
        await api.set(Self.value("consent_required")); await router.accountSignal(); #expect(router.destination == .consent)
        await api.set(Self.value("setup_required", missing: ["avatar", "street_icon"])); await router.foreground(); #expect(router.destination == .setup_avatar)
        await api.set(Self.value("suspended")); await connection.membershipRequired?(await auth.identityGeneration()); #expect(router.destination == .blocked_access)
        await api.set(Self.value("withdrawn")); await router.accountSignal(); #expect(router.account?.status == .withdrawn)
        #expect(await api.calls == 5)
        await connection.membershipRequired?(UUID()); #expect(await api.calls == 5)
    }
    @Test func welcomeTimerAndRepeatedRefresh() async throws {
        let auth = try await auth(); let api = AccountServer(Self.value("setup_required", missing: ["street_icon"])); let sleeper = WelcomeSleeper()
        let router = AccountRouter(auth: auth, connection: ConnectionState(), sleep: { await sleeper.sleep($0) }, makeAPI: { _ in api })
        await router.start(); await api.set(Self.value("active")); await router.refresh()
        #expect(router.destination == .welcome_done)
        try await eventually { await sleeper.duration != nil }
        #expect(await sleeper.duration == DeviceRules.welcomeDuration)
        await router.foreground(); #expect(router.destination == .welcome_done)
        await sleeper.finish()
        try await eventually { router.destination != .welcome_done }
        #expect(router.destination == .home)
        await router.refresh(); #expect(router.destination == .home)
    }
    @Test(arguments: [false, true]) func timerCannotOverrideIdentityOrSuspension(identity: Bool) async throws {
        let auth = try await auth(); let api = AccountServer(Self.value("setup_required", missing: ["street_icon"])); let sleeper = WelcomeSleeper()
        let router = AccountRouter(auth: auth, connection: ConnectionState(), sleep: { await sleeper.sleep($0) }, makeAPI: { _ in api })
        await router.start(); await api.set(Self.value("active")); await router.refresh()
        try await eventually { await sleeper.duration != nil }
        if identity { try await auth.clear() }
        else { await api.set(Self.value("suspended")); await router.accountSignal() }
        await sleeper.finish()
        for _ in 0..<20 { await Task.yield() }
        #expect(router.destination == (identity ? .welcome : .blocked_access))
        if identity { #expect(router.account == nil) }
    }
    @Test func malformedResponseDoesNotEnterHome() async throws {
        let auth = try await auth(); let api = AccountServer(Self.value("setup_required"))
        let router = AccountRouter(auth: auth, connection: ConnectionState(), makeAPI: { _ in api }); await router.start()
        #expect(router.destination == .launch && router.stateKey == "st.offline" && router.account == nil)
    }
}

struct P20IntegrationTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["P20_URL"] != nil)) @MainActor
    func newAccountThroughSetup() async throws {
        let env = ProcessInfo.processInfo.environment
        let config = BackendConfiguration(url: URL(string: env["P20_URL"]!)!, publicKey: env["P20_KEY"]!)
        let transport = HTTPTransport(configuration: config)
        let store = TestCredentials(); let auth = try AuthSession(transport: transport, store: store)
        let connection = ConnectionState()
        let router = AccountRouter(auth: auth, connection: connection, makeAPI: { StreetClient(transport: transport, auth: auth, connection: connection, sessionID: $0) })
        await router.start(); #expect(router.destination == .welcome)
        try await auth.login(email: env["P20_EMAIL"]!, code: env["P20_CODE"]!)
        await router.refresh(); #expect(router.destination == .consent)
        let credentials = try #require(await auth.current())
        let api = StreetClient(transport: transport, auth: auth, connection: connection, sessionID: credentials.sessionID)
        let policy = try await api.call("policy_get")
        _ = try await api.call("consent_accept", payload: ["age_band": .string("18_plus"), "guardian_declared": .bool(false), "policy_version": policy["version"], "terms_accepted": .bool(true)])
        await router.refresh(); #expect(router.destination == .invite_scan)
        _ = try await api.call("invite_accept", payload: ["code": .string(env["P20_INVITE"]!)])
        await router.refresh(); #expect(router.destination == .setup_name)
        let profile = try await api.call("profile_save", payload: ["name": .string("P" + String(UUID().uuidString.prefix(8)))])
        await router.refresh(); #expect(router.destination == .setup_avatar)
        func upload(_ bucket: String, path: JSONValue) async throws {
            let path = try #require(path.string)
            let lease = try await auth.authorize()
            var request = URLRequest(url: config.url.appendingPathComponent("storage/v1/object/" + bucket + "/" + path))
            request.httpMethod = "POST"; request.httpBody = Data(base64Encoded: env["P20_IMAGE"]!)
            request.setValue(config.publicKey, forHTTPHeaderField: "apikey")
            request.setValue("Bearer " + lease.token, forHTTPHeaderField: "Authorization")
            request.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
            let (_, response) = try await transport.session.data(for: request)
            #expect((response as? HTTPURLResponse)?.statusCode == 200)
        }
        try await upload("avatars", path: profile["avatar_upload_path"])
        _ = try await api.call("profile_avatar_set", payload: ["path": profile["avatar_upload_path"]])
        await router.refresh(); #expect(router.destination == .setup_icon)
        let icon = try await api.call("street_icon_prepare")
        try await upload("street-icons", path: icon["upload_path"])
        _ = try await api.call("street_icon_publish", payload: ["id": icon["id"]])
        await router.refresh(); #expect(router.destination == .welcome_done && router.account?.status == .active)
        try await Task.sleep(for: .seconds(DeviceRules.welcomeDuration))
        // タイマーも MainActor 上で完了するのを待つ。
        for _ in 0..<100 where router.destination == .welcome_done { await Task.yield() }
        #expect(router.destination == .home)
        let reopened = AccountRouter(auth: auth, connection: connection, makeAPI: { _ in api })
        await reopened.start(); #expect(reopened.destination == .home)
    }
}

final class P20Protocol: URLProtocol, @unchecked Sendable {
    static let lock = NSLock()
    nonisolated(unsafe) static var handler: (@Sendable (URLRequest) throws -> (Int, JSONValue))?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        do {
            let handler = Self.lock.withLock { Self.handler! }
            let (status, value) = try handler(request)
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: try JSONEncoder().encode(value))
            client?.urlProtocolDidFinishLoading(self)
        } catch { client?.urlProtocol(self, didFailWithError: error) }
    }
    override func stopLoading() {}
}

@Suite(.serialized) @MainActor struct P20TransportTests {
    func transport(_ handler: @escaping @Sendable (URLRequest) throws -> (Int, JSONValue)) -> HTTPTransport {
        P20Protocol.lock.withLock { P20Protocol.handler = handler }
        let configuration = HTTPTransport.sessionConfiguration(); configuration.protocolClasses = [P20Protocol.self]
        return HTTPTransport(configuration: BackendConfiguration(url: URL(string: "https://example.invalid")!, publicKey: ""), session: URLSession(configuration: configuration))
    }
    @Test(arguments: [false, true]) func unauthorizedRefresh(success: Bool) async throws {
        let credentials = LoginCredentials(accessToken: "", refreshToken: "", expiresAt: .distantFuture, user: UUID(), sessionID: UUID(), review: false)
        let rpc = TestCounter(); let refresh = TestCounter()
        let transport = transport { request in
            if request.url?.path == "/auth/v1/token" {
                refresh.increment()
                if !success { return (401, .null) }
                let claims = try JSONEncoder().encode(JSONValue.object(["session_id": .id(credentials.sessionID)]))
                let token = "e30." + claims.base64EncodedString().replacingOccurrences(of: "=", with: "") + ".x"
                return (200, .object(["access_token": .string(token), "refresh_token": .string(""), "expires_at": .number(Date.distantFuture.timeIntervalSince1970), "user": .object(["id": .id(credentials.user)])]))
            }
            rpc.increment()
            return rpc.value == 1 ? (401, .null) : (200, P20AccountTests.value("active"))
        }
        let store = TestCredentials(); let auth = try AuthSession(transport: transport, store: store); try await auth.install(credentials)
        let connection = ConnectionState()
        let router = AccountRouter(auth: auth, connection: connection, makeAPI: { StreetClient(transport: transport, auth: auth, connection: connection, sessionID: $0) })
        await router.start()
        #expect(router.destination == (success ? .home : .welcome))
        #expect(refresh.value == 1 && rpc.value == (success ? 2 : 1))
        #expect((store.read() != nil) == success)
    }
    @Test func membershipRequiredFromAnyOperation() async throws {
        let counter = TestCounter()
        let transport = transport { request in
            let body = try P19CoreTests().body(request)
            if body["operation"].string == "account_access" {
                counter.increment()
                return (200, P20AccountTests.value(counter.value == 1 ? "active" : "consent_required"))
            }
            return (403, .object(["message": .string("membership_required")]))
        }
        let auth = try AuthSession(transport: transport, store: TestCredentials())
        try await auth.install(LoginCredentials(accessToken: "", refreshToken: "", expiresAt: .distantFuture, user: UUID(), sessionID: UUID(), review: true))
        let connection = ConnectionState(); let session = try #require(await auth.current()).sessionID
        let api = StreetClient(transport: transport, auth: auth, connection: connection, sessionID: session)
        let router = AccountRouter(auth: auth, connection: connection, makeAPI: { _ in api }); await router.start()
        do { _ = try await api.call("profile_get"); Issue.record("誤りが必要") }
        catch let error as APIError { #expect(error.word == "membership_required") }
        #expect(router.destination == .consent && counter.value == 2)
    }
    @Test func responseFromPreviousIdentityIsDiscarded() async throws {
        let gate = DispatchSemaphore(value: 0); let started = TestCounter()
        let transport = transport { _ in
            started.increment(); gate.wait(); return (200, P20AccountTests.value("active"))
        }
        let auth = try AuthSession(transport: transport, store: TestCredentials())
        try await auth.install(LoginCredentials(accessToken: "", refreshToken: "", expiresAt: .distantFuture, user: UUID(), sessionID: UUID(), review: true))
        let connection = ConnectionState()
        let router = AccountRouter(auth: auth, connection: connection, makeAPI: { StreetClient(transport: transport, auth: auth, connection: connection, sessionID: $0) })
        let pending = Task { await router.start() }
        try await eventually { started.value > 0 }
        try await auth.clear(); gate.signal(); await pending.value
        #expect(router.destination == .welcome && router.account == nil)
    }
}

actor DeferredAccountServer: StreetCalling {
    var pending: [CheckedContinuation<JSONValue, Never>] = []
    func call(_ operation: String, payload: [String: JSONValue]) async throws -> JSONValue {
        await withCheckedContinuation { pending.append($0) }
    }
    func finish(_ index: Int, _ value: JSONValue) { pending[index].resume(returning: value) }
}

extension P20AccountTests {
    @Test func olderFetchCannotOverwriteNewerState() async throws {
        let auth = try await auth(); let api = DeferredAccountServer()
        let router = AccountRouter(auth: auth, connection: ConnectionState(), makeAPI: { _ in api })
        let first = Task { await router.start() }
        try await eventually { await api.pending.count >= 1 }
        let second = Task { await router.foreground() }
        try await eventually { await api.pending.count >= 2 }
        await api.finish(1, Self.value("suspended")); await second.value
        await api.finish(0, Self.value("active")); await first.value
        #expect(router.destination == .blocked_access && router.account?.status == .suspended)
    }
}

@MainActor private func eventually(_ condition: () async -> Bool) async throws {
    let deadline = ContinuousClock.now + .seconds(DeviceRules.timeout)
    while !(await condition()), ContinuousClock.now < deadline { await Task.yield() }
    try #require(await condition(), "非同期の処理が期限内に完了する")
}

extension P20TransportTests {
    @Test func expiredCredentialsRejectedByRefreshAreCleared() async throws {
        let transport = transport { request in
            #expect(request.url?.path == "/auth/v1/token")
            return (401, .null)
        }
        let store = TestCredentials(); let auth = try AuthSession(transport: transport, store: store)
        try await auth.install(LoginCredentials(accessToken: "", refreshToken: "", expiresAt: .distantPast, user: UUID(), sessionID: UUID(), review: false))
        let connection = ConnectionState()
        let router = AccountRouter(auth: auth, connection: connection, makeAPI: { StreetClient(transport: transport, auth: auth, connection: connection, sessionID: $0) })
        await router.start()
        #expect(router.destination == .welcome && router.account == nil && store.read() == nil)
    }
}

extension P20AccountTests {
    @Test func oldFailureCannotClearNewLogin() async throws {
        let auth = try await auth(); let old = await auth.identityGeneration()
        let next = LoginCredentials(accessToken: "", refreshToken: "", expiresAt: .distantFuture, user: UUID(), sessionID: UUID(), review: true)
        try await auth.install(next)
        await #expect(throws: ClientFailure.staleSession) { try await auth.clear(expectedGeneration: old) }
        #expect(await auth.current() == next)
    }
}
