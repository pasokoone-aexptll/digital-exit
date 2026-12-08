import Foundation
import Testing
@testable import DigitalExit

actor PushAPI: StreetCalling {
    var calls: [[String: JSONValue]] = []
    func call(_ operation: String, payload: [String: JSONValue]) async throws -> JSONValue {
        calls.append(payload)
        return .object(["registered": .bool(payload["action"] == .string("register"))])
    }
}
@MainActor final class FakePush: PushDevice {
    var allowed = true
    var requests: [Bool] = []
    var registrations = 0
    var canceled = false
    func permission(request: Bool) async throws -> Bool { requests.append(request); return allowed }
    func register() async throws -> Data { registrations += 1; return Data([0, 15, 255]) }
    func cancel() { canceled = true }
}
@Suite @MainActor struct P25NotificationTests {
    func settle() async { for _ in 0..<100 { await Task.yield() } }
    @Test func registrationAndPermissionTiming() async {
        let device = FakePush(); let api = PushAPI(); let push = PushCoordinator(device: device, api: api)
        push.foreground(homeOpened: false); await settle()
        #expect(device.requests == [false]); #expect(device.registrations == 0)
        push.foreground(homeOpened: true); await settle()
        #expect(device.requests == [false, true]); #expect(device.registrations == 1)
        let calls = await api.calls
        #expect(calls == [["action": .string("register"), "environment": .string(PushCoordinator.environment), "token": .string("000fff")]])
    }
    @Test func revokedAndLogoutRemoveWithoutToken() async throws {
        let device = FakePush(); device.allowed = false
        let api = PushAPI(); let push = PushCoordinator(device: device, api: api)
        push.foreground(homeOpened: true); await settle()
        try await push.remove()
        #expect(await api.calls == [["action": .string("remove")], ["action": .string("remove")]])
        #expect(device.registrations == 0)
    }
    @Test func destinationAndMapToast() {
        #expect(PushDelegate.foregroundOptions == [.banner, .sound, .badge])
        #expect((0..<8).map(RealtimeClient.retryDelay) == DeviceRules.realtimeRetry + Array(repeating: DeviceRules.realtimeRetry.last!, count: 4))
        let push = PushCoordinator(device: FakePush(), api: PushAPI())
        let before = push.refreshNotifications
        push.tapped(); #expect(push.destination == .notifications); #expect(before != push.refreshNotifications)
        push.presented(kind: "pin_changed"); #expect(push.mapToastKey == nil)
        push.mapVisible = true; push.presented(kind: "pin_changed")
        #expect(push.mapToastKey == "txt.map.pin_changed")
    }
    @Test func invalidationStopsWork() async {
        let device = FakePush(); let api = PushAPI(); let push = PushCoordinator(device: device, api: api)
        push.invalidate(); push.foreground(homeOpened: true); await settle()
        #expect(device.canceled); #expect(await api.calls.isEmpty)
    }
    @Test func requestHasNoQueryOrCache() {
        let request = RealtimeClient.request(BackendConfiguration(url: URL(string: "https://example.test")!, publicKey: "fixture"), token: "fixture-token")
        #expect(request.url?.query == nil)
        #expect(request.value(forHTTPHeaderField: "apikey") == "fixture")
        #expect(request.value(forHTTPHeaderField: "x-api-key") == "fixture-token")
        #expect(HTTPTransport.sessionConfiguration().urlCache == nil)
    }
    @Test func malformedAndExtraKeys() throws {
        func value(_ what: String, topic: String = "street") -> JSONValue {
            .object(["event": .string("broadcast"), "topic": .string(topic), "payload": .object([
                "type": .string("broadcast"), "event": .string("changed"), "payload": .object([
                    "type": .string("changed"), "what": .string(what), "id": .string("extra")])])])
        }
        for what in ["pin", "chat"] { #expect(RealtimeClient.changed(value(what), streetTopic: "street", userTopic: "user")?.rawValue == what) }
        for what in ["account", "notification", "visibility"] { #expect(RealtimeClient.changed(value(what, topic: "user"), streetTopic: "street", userTopic: "user")?.rawValue == what) }
        #expect(RealtimeClient.changed(value("account"), streetTopic: "street", userTopic: "user") == nil)
        #expect(RealtimeClient.changed(value("unknown"), streetTopic: "street", userTopic: "user") == nil)
        #expect(RealtimeClient.changed(.null, streetTopic: "street", userTopic: "user") == nil)
    }
}

actor SignalRecorder {
    var events: [RealtimeClient.Event] = []
    func add(_ event: RealtimeClient.Event) { events.append(event) }
    func count(_ event: RealtimeClient.Event) -> Int { events.filter { $0 == event }.count }
}
struct P25RealtimeIntegrationTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["P25_URL"] != nil)) func localSignalsReconnectAndBackground() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let url = env["P25_URL"], let key = env["P25_KEY"], let token = env["P25_TOKEN"],
              let user = env["P25_USER"].flatMap(UUID.init(uuidString:)),
              let street = env["P25_STREET"].flatMap(UUID.init(uuidString:)),
              let control = env["P25_CONTROL"], let secret = env["P25_CONTROL_TOKEN"] else { return }
        let client = RealtimeClient(configuration: BackendConfiguration(url: URL(string: url)!, publicKey: key),
            street: street, user: user, authorize: { token })
        let recorder = SignalRecorder()
        let consumer = Task { for await event in client.events { await recorder.add(event) } }
        func wait(_ event: RealtimeClient.Event, count: Int = 1) async throws {
            let deadline = Date().addingTimeInterval(DeviceRules.realtimeHeartbeat + DeviceRules.timeout * 3)
            while await recorder.count(event) < count, Date() < deadline { try await Task.sleep(for: .milliseconds(100)) }
            #expect(await recorder.count(event) >= count)
        }
        func command(_ path: String) async throws {
            var request = URLRequest(url: URL(string: control+path)!)
            request.httpMethod = "POST"; request.setValue("Bearer "+secret, forHTTPHeaderField: "Authorization")
            let (_, response) = try await URLSession.shared.data(for: request)
            #expect((response as? HTTPURLResponse)?.statusCode == 200)
        }
        await client.foreground(true)
        try await wait(.connected)
        await client.updateAccessToken(token)
        try await command("/signal")
        try await wait(.changed(.pin)); try await wait(.changed(.account))
        try await command("/restart")
        try await wait(.connected, count: 2)
        await client.foreground(false)
        let before = await recorder.count(.connected)
        try await Task.sleep(for: .seconds(DeviceRules.realtimeRetry[0] * 2))
        #expect(await recorder.count(.connected) == before)
        await client.foreground(true); try await wait(.connected, count: before+1)
        await client.foreground(false); consumer.cancel()
    }
}

actor FakeSignalSocket: SignalSocket {
    nonisolated let incoming: AsyncThrowingStream<Data, Error>
    nonisolated let output: AsyncThrowingStream<Data, Error>.Continuation
    var sent: [JSONValue] = []
    init() { (incoming, output) = AsyncThrowingStream.makeStream() }
    func send(_ data: Data) async throws {
        let value = try JSONDecoder().decode(JSONValue.self, from: data)
        sent.append(value)
        if value["event"] == .string("phx_join") {
            output.yield(try JSONEncoder().encode(JSONValue.object(["event": .string("phx_reply"),
                "topic": value["topic"], "ref": value["ref"], "payload": .object(["status": .string("ok")])])))
        }
    }
    func receive() async throws -> Data {
        var iterator = incoming.makeAsyncIterator()
        guard let data = try await iterator.next() else { throw ClientFailure.offline }
        return data
    }
    nonisolated func close() { output.finish() }
}
struct P25SocketTests {
    @Test func privateJoinsForegroundAndTokenUpdates() async throws {
        let socket = FakeSignalSocket()
        let client = RealtimeClient(configuration: BackendConfiguration(url: URL(string: "http://example.test")!, publicKey: "fixture"),
            street: UUID(), user: UUID(), authorize: { "first" }, factory: { _ in socket })
        #expect(await socket.sent.isEmpty)
        let consumer = Task { for await event in client.events { if event == .connected { return } } }
        await client.foreground(true); await consumer.value
        await client.updateAccessToken("renewed")
        let sent = await socket.sent
        #expect(sent.filter { $0["event"] == .string("phx_join") }.count == 2)
        #expect(sent.prefix(2).allSatisfy { $0["payload"]["config"]["private"].bool })
        #expect(sent.suffix(2).allSatisfy { $0["event"] == .string("access_token") && $0["payload"]["access_token"] == .string("renewed") })
        await client.foreground(false)
    }
}

@MainActor final class WaitingPush: PushDevice {
    var continuation: CheckedContinuation<Data, Error>?
    var registrations = 0
    func permission(request: Bool) async throws -> Bool { true }
    func register() async throws -> Data {
        registrations += 1
        return try await withCheckedThrowingContinuation { continuation = $0 }
    }
    func cancel() { continuation?.resume(throwing: ClientFailure.offline); continuation = nil }
}
@Suite @MainActor struct P25StateTests {
    @Test func timeoutRetriesOnlyNextForeground() async throws {
        let device = WaitingPush(); let sleeper = WelcomeSleeper(); let api = PushAPI()
        let push = PushCoordinator(device: device, api: api, sleep: { await sleeper.sleep($0) })
        push.foreground(homeOpened: true)
        try await p25Eventually { let duration = await sleeper.duration; return device.registrations == 1 && duration != nil }
        #expect(await sleeper.duration == DeviceRules.pushTimeout)
        await sleeper.finish()
        try await p25Eventually { push.failed }
        #expect(await api.calls.isEmpty); #expect(device.registrations == 1)
        push.foreground(homeOpened: true)
        try await p25Eventually { device.registrations == 2 }
        push.invalidate(); await sleeper.finish()
    }
    @Test func accountSignalReconnectOfflineAndRefreshHints() async throws {
        let auth = try await P20AccountTests().auth()
        let api = AccountServer(P20AccountTests.value("active"))
        let router = AccountRouter(auth: auth, connection: ConnectionState(), makeAPI: { _ in api })
        await router.start()
        let state = SignalState(); state.mapVisible = true
        let fixture = NotificationFetchFixture()
        state.fetchNotifications = {
            fixture.calls += 1
            if fixture.fail { throw ClientFailure.offline }
            return .object(["items": .array([])])
        }
        let cached = router.account; let revision = state.revision
        await state.receive(.retry(DeviceRules.realtimeRetry[0]), account: router)
        #expect(state.stateKey == "st.offline"); #expect(state.toastKey != nil)
        #expect(router.account == cached); #expect(state.revision == revision)
        await state.receive(.connected, account: router)
        #expect(state.revision != revision); #expect(await api.calls == 2)
        let notifications = state.notificationRevision
        await state.receive(.changed(.notification), account: router)
        #expect(state.notificationRevision != notifications)
        #expect(fixture.calls == 2)
        let saved = state.notifications
        fixture.fail = true
        await state.receive(.changed(.notification), account: router)
        #expect(state.notifications == saved); #expect(state.stateKey == "st.offline")
        await api.set(P20AccountTests.value("consent_required"))
        await state.receive(.changed(.account), account: router)
        #expect(router.destination == .consent)
        let visible = state.revision
        await state.receive(.changed(.visibility), account: router)
        #expect(state.revision != visible)
    }
}

@MainActor struct P25ExitNotificationTests {
    @Test func localExitOnlyWhenPermitted() async throws {
        var count = 0
        for allowed in [false, true] {
            try await ExitNotification.deliver(key: "txt.exit.notification", permitted: { allowed }, enqueue: { request in
                count += 1
                #expect(request.trigger == nil)
                #expect(request.content.body == NSLocalizedString("txt.exit.notification", comment: ""))
            })
            #expect(count == (allowed ? 1 : 0))
        }
    }
}

@MainActor private func p25Eventually(_ condition: () async -> Bool) async throws {
    let deadline = Date().addingTimeInterval(DeviceRules.timeout)
    while !(await condition()), Date() < deadline { try await Task.sleep(for: .milliseconds(10)) }
    #expect(await condition())
}

@MainActor struct P25HeartbeatTests {
    @Test func heartbeatUsesConfiguredInterval() async throws {
        let socket = FakeSignalSocket(); let sleeper = WelcomeSleeper()
        let client = RealtimeClient(configuration: BackendConfiguration(url: URL(string: "http://example.test")!, publicKey: "fixture"),
            street: UUID(), user: UUID(), authorize: { "fixture" }, factory: { _ in socket }, sleep: { duration in
                if duration == DeviceRules.realtimeHeartbeat { await sleeper.sleep(duration) }
                else { try await Task.sleep(for: .seconds(duration)) }
            })
        await client.foreground(true)
        try await p25Eventually { await sleeper.duration == DeviceRules.realtimeHeartbeat }
        await sleeper.finish()
        try await p25Eventually { await socket.sent.contains { $0["event"] == .string("heartbeat") && $0["topic"] == .string("phoenix") } }
        await client.foreground(false)
    }
}

@MainActor private final class NotificationFetchFixture { var calls = 0; var fail = false }
