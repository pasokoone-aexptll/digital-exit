import Foundation
import Observation

protocol SignalSocket: Sendable {
    func send(_ data: Data) async throws
    func receive() async throws -> Data
    func close()
}
final class SystemSignalSocket: SignalSocket, Sendable {
    let task: URLSessionWebSocketTask
    let session: URLSession
    init(request: URLRequest) {
        session = URLSession(configuration: HTTPTransport.sessionConfiguration())
        task = session.webSocketTask(with: request); task.resume()
    }
    func send(_ data: Data) async throws { try await task.send(.string(String(decoding: data, as: UTF8.self))) }
    func receive() async throws -> Data {
        switch try await task.receive() {
        case .data(let data): return data
        case .string(let text): return Data(text.utf8)
        @unknown default: throw ClientFailure.invalidResponse
        }
    }
    func close() { task.cancel(with: .goingAway, reason: nil); session.invalidateAndCancel() }
}

enum ChangeSignal: String, Sendable { case pin, chat, notification, visibility, account }
actor RealtimeClient {
    enum Event: Sendable, Equatable { case connected, changed(ChangeSignal), retry(TimeInterval) }
    nonisolated let events: AsyncStream<Event>
    private let output: AsyncStream<Event>.Continuation
    private let configuration: BackendConfiguration
    private let topics: [String]
    private let authorize: @Sendable () async throws -> String
    private let factory: @Sendable (URLRequest) -> any SignalSocket
    private let sleep: @Sendable (TimeInterval) async throws -> Void
    private var worker: Task<Void, Never>?
    private var socket: (any SignalSocket)?
    private var reference = 0
    private var heartbeatReference: String?
    private var generation = UUID()
    init(configuration: BackendConfiguration, street: UUID, user: UUID,
         authorize: @escaping @Sendable () async throws -> String,
         factory: @escaping @Sendable (URLRequest) -> any SignalSocket = { SystemSignalSocket(request: $0) },
         sleep: @escaping @Sendable (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }) {
        self.configuration = configuration; self.authorize = authorize; self.factory = factory; self.sleep = sleep
        topics = ["realtime:street:" + street.uuidString.lowercased(), "realtime:user:" + user.uuidString.lowercased()]
        (events, output) = AsyncStream.makeStream()
    }
    static func request(_ config: BackendConfiguration, token: String) -> URLRequest {
        var url = URLComponents(url: config.url.appendingPathComponent("realtime/v1/websocket"), resolvingAgainstBaseURL: false)!
        url.scheme = url.scheme == "https" ? "wss" : "ws"
        url.query = nil; url.fragment = nil
        var request = URLRequest(url: url.url!)
        request.setValue(config.publicKey, forHTTPHeaderField: "apikey")
        request.setValue(token, forHTTPHeaderField: "x-api-key")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return request
    }
    func foreground(_ active: Bool) {
        if !active {
            generation = UUID(); worker?.cancel(); worker = nil; socket?.close(); socket = nil
        } else if worker == nil {
            let id = generation
            worker = Task { await run(id) }
        }
    }
    func updateAccessToken(_ token: String) async {
        guard let socket else { return }
        do { for topic in topics { _ = try await send(socket, topic, "access_token", ["access_token": .string(token)]) } }
        catch { socket.close() }
    }
    private func send(_ socket: any SignalSocket, _ topic: String, _ event: String, _ payload: [String: JSONValue]) async throws -> String {
        reference += 1; let ref = String(reference)
        if event == "heartbeat" { heartbeatReference = ref }
        try await socket.send(JSONEncoder().encode(JSONValue.object(["topic": .string(topic), "event": .string(event), "ref": .string(ref), "payload": .object(payload)])))
        return ref
    }
    static func changed(_ envelope: JSONValue, streetTopic: String, userTopic: String) -> ChangeSignal? {
        let body = envelope["payload"]
        guard envelope["event"] == .string("broadcast"), body["type"] == .string("broadcast"),
              body["event"] == .string("changed"), body["payload"]["type"] == .string("changed"),
              let what = body["payload"]["what"].string.flatMap(ChangeSignal.init(rawValue:)) else { return nil }
        if envelope["topic"] == .string(streetTopic), [.pin, .chat].contains(what) { return what }
        if envelope["topic"] == .string(userTopic), [.notification, .visibility, .account].contains(what) { return what }
        return nil
    }
    static func retryDelay(_ attempt: Int) -> TimeInterval { DeviceRules.realtimeRetry[min(max(attempt, 0), DeviceRules.realtimeRetry.count - 1)] }
    private func run(_ id: UUID) async {
        var attempt = 0
        while !Task.isCancelled, generation == id {
            var timeout: Task<Void, Never>?
            var heartbeat: Task<Void, Never>?
            var current: (any SignalSocket)?
            do {
                let token = try await authorize()
                try Task.checkCancellation()
                guard generation == id else { return }
                let connection = factory(Self.request(configuration, token: token)); current = connection; socket = connection
                heartbeatReference = nil
                timeout = Task { [sleep] in
                    do { try await sleep(DeviceRules.timeout); connection.close() } catch { }
                }
                var joins: [String: String] = [:]
                for topic in topics {
                    joins[topic] = try await send(connection, topic, "phx_join", ["access_token": .string(token), "config": .object([
                        "private": .bool(true), "broadcast": .object(["ack": .bool(false), "self": .bool(false)]),
                        "presence": .object(["enabled": .bool(false)]), "postgres_changes": .array([])])])
                }
                var joined = Set<String>()
                while !Task.isCancelled, generation == id {
                    let data = try await connection.receive()
                    guard generation == id, !Task.isCancelled else { break }
                    guard let value = try? JSONDecoder().decode(JSONValue.self, from: data) else { continue }
                    let topic = value["topic"].string ?? ""
                    if value["event"] == .string("phx_reply"), let ref = joins[topic], value["ref"] == .string(ref) {
                        guard value["payload"]["status"] == .string("ok") else { throw ClientFailure.offline }
                        joined.insert(topic)
                        if joined.count == topics.count, heartbeat == nil {
                            timeout?.cancel(); attempt = 0; output.yield(.connected)
                            heartbeat = Task { await self.heartbeats(connection, id: id) }
                        }
                    } else if topic == "phoenix", value["event"] == .string("phx_reply"),
                              value["ref"].string == heartbeatReference, value["payload"]["status"] == .string("ok") {
                        heartbeatReference = nil
                    } else if topics.contains(topic), ["phx_error", "phx_close"].contains(value["event"].string ?? "") {
                        throw ClientFailure.offline
                    } else if joined.contains(topic), let what = Self.changed(value, streetTopic: topics[0], userTopic: topics[1]) {
                        output.yield(.changed(what))
                    }
                }
            } catch { /* エラーの説明・URL・ペイロードは出力しない。 */ }
            timeout?.cancel(); heartbeat?.cancel(); current?.close()
            guard generation == id, !Task.isCancelled else { return }
            socket = nil
            let delay = Self.retryDelay(attempt)
            attempt += 1; output.yield(.retry(delay))
            do { try await sleep(delay) } catch { return }
        }
    }
    private func heartbeats(_ connection: any SignalSocket, id: UUID) async {
        do {
            try await sleep(DeviceRules.realtimeHeartbeat)
            while generation == id, !Task.isCancelled {
                let token = try await authorize(); try Task.checkCancellation()
                await updateAccessToken(token)
                _ = try await send(connection, "phoenix", "heartbeat", [:])
                try await sleep(DeviceRules.timeout)
                guard heartbeatReference == nil else { throw ClientFailure.offline }
                try await sleep(DeviceRules.realtimeHeartbeat - DeviceRules.timeout)
            }
        } catch { if !Task.isCancelled { connection.close() } }
    }
}

// 画面は revision の変化で自分の権限で再取得する。気配のポーリングとは分離する。
@MainActor @Observable final class SignalState {
    private(set) var revision = UUID()
    func refreshVisibleContent() { lastChange = nil; revision = UUID() }
    private(set) var notificationRevision = UUID()
    private(set) var lastChange: ChangeSignal?
    private(set) var notifications: JSONValue?
    @ObservationIgnored var fetchNotifications: (@MainActor () async throws -> JSONValue)?
    @ObservationIgnored private var identity = UUID()
    private var notificationFailed = false
    var notificationsFailed: Bool { notificationFailed }
    // 成功した了解を、一覧とタブの印へ同時に反映する。
    func acknowledgedNotification(_ id: String) {
        guard case .array(let items) = notifications?["items"] else { return }
        identity = UUID()
        notifications = .object(["items": .array(items.filter { $0["id"].string != id })])
        notificationRevision = UUID()
    }
    func expireNotifications(at now: Date) {
        guard case .array(let items) = notifications?["items"] else { return }
        let remaining = items.filter {
            guard let created = ServerClock.date($0["created_at"]) else { return true }
            return created.addingTimeInterval(DeviceRules.notificationLifetime) > now
        }
        guard remaining.count != items.count else { return }
        identity = UUID()
        notifications = .object(["items": .array(remaining)])
        notificationRevision = UUID()
    }
    func reset() {
        identity = UUID(); notifications = nil; fetchNotifications = nil
        disconnected = false; notificationFailed = false; lastChange = nil
        revision = UUID(); notificationRevision = UUID()
    }
    func refreshNotifications() async {
        guard let fetchNotifications else { return }
        let expected = identity
        do {
            let value = try await fetchNotifications()
            guard identity == expected else { return }
            notifications = value; notificationFailed = false; notificationRevision = UUID()
        } catch { if identity == expected { notificationFailed = true } }
    }
    private var disconnected = false
    private let connection: ConnectionState
    init(connection: ConnectionState = ConnectionState()) { self.connection = connection }
    var offline: Bool { disconnected || notificationFailed || connection.offline }
    var mapVisible = false
    var stateKey: String? { offline ? "st.offline" : nil }
    var toastKey: String? { offline && mapVisible ? "txt.state.offline" : nil }
    func receive(_ event: RealtimeClient.Event, account: AccountRouter) async {
        switch event {
        case .connected: disconnected = false; lastChange = nil; revision = UUID(); notificationRevision = UUID(); await account.accountSignal(); await refreshNotifications()
        case .retry: disconnected = true
        case .changed(let what):
            lastChange = what
            if what == .notification { notificationRevision = UUID(); await refreshNotifications() }
            else if what == .account { await account.accountSignal() }
            else { revision = UUID() }
        }
    }
}
