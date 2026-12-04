import SwiftUI
import Observation
import Network

// Auth・通知・滞在の接続。画面からは既存 Core の入口を呼ぶ。
@MainActor @Observable final class AppSession {
    let transport: HTTPTransport
    let auth: AuthSession
    let router: AccountRouter
    let connection: ConnectionState
    @ObservationIgnored private let networkMonitor = NWPathMonitor()
    var homeWasOpened = false
    var push: PushCoordinator?
    let signals: SignalState
    private var realtime: RealtimeClient?
    private var signalTask: Task<Void, Never>?
    private var signalSession: UUID?
    private var foreground = true
    private var signalGeneration = UUID()
    private var connectingSignals = false
    var stickerWriter: StickerWriter?
    var visit: VisitCoordinator?
    private var visitSession: UUID?
    private var visitIntent: IntentStore?
    private var visitClock: ServerClock?

    init() throws {
        let configuration = try BackendConfiguration()
        let transport = HTTPTransport(configuration: configuration)
        let auth = try AuthSession(transport: transport, store: KeychainCredentials(service: configuration.url.absoluteString))
        let connection = ConnectionState()
        self.transport = transport; self.auth = auth; self.connection = connection
        signals = SignalState(connection: connection)
        router = AccountRouter(auth: auth, connection: connection) { id in
            StreetClient(transport: transport, auth: auth, connection: connection, sessionID: id)
        }
        networkMonitor.pathUpdateHandler = { [weak self] path in
            let connected = path.status == .satisfied
            Task { @MainActor [weak self] in
                guard let self else { return }
                if connected {
                    self.connection.offline = false
                    await self.router.foreground()
                    try? await self.resumeVisit()
                } else { self.connection.offline = true }
            }
        }
        networkMonitor.start(queue: DispatchQueue(label: "VisitConnectivity"))
    }
    func notificationsForeground(_ active: Bool) async {
        foreground = active
        if !active { await realtime?.foreground(false); return }
        guard let credentials = await auth.current() else { return }
        let api = StreetClient(transport: transport, auth: auth, connection: connection, sessionID: credentials.sessionID)
        if signalSession != credentials.sessionID {
            push?.invalidate(); await realtime?.foreground(false); signalTask?.cancel()
            signalSession = credentials.sessionID
            push = PushCoordinator(device: PhonePushDevice.shared, api: api)
            signals.fetchNotifications = { try await api.call("notification_list", payload: [:]) }
            push?.didTap = { [weak self] in Task { await self?.signals.refreshNotifications() } }
            PushDelegate.coordinator = push
            if PushDelegate.pendingTap { push?.tapped(); PushDelegate.pendingTap = false }
        }
        push?.foreground(homeOpened: homeWasOpened && router.destination == .home)
        guard router.account?.status == .active else { await realtime?.foreground(false); return }
        if realtime == nil {
            guard !connectingSignals else { return }
            connectingSignals = true
            defer { connectingSignals = false }
            let generation = signalGeneration
            do {
                let value = try await api.call("street_get", payload: [:])
                guard foreground, generation == signalGeneration,
                      let street = value["id"].string.flatMap(UUID.init(uuidString:)) else { return }
                let auth = self.auth
                let client = RealtimeClient(configuration: transport.configuration, street: street, user: credentials.user,
                    authorize: { try await auth.authorize().token })
                realtime = client
                await auth.observeToken { token in await client.updateAccessToken(token) }
                signalTask = Task { [weak self] in
                    for await event in client.events {
                        guard let self, !Task.isCancelled, self.foreground, self.signalGeneration == generation else { continue }
                        await self.signals.receive(event, account: self.router)
                    }
                }
            } catch { return }
        }
        await realtime?.foreground(foreground)
    }
    func openedHome() {
        guard router.destination == .home else { return }
        homeWasOpened = true
        push?.foreground(homeOpened: true)
    }
    func resumeVisit() async throws {
        guard let credentials = await auth.current() else { visit?.invalidate(); visit = nil; return }
        if visitSession != credentials.sessionID {
            visit?.invalidate()
            let intent = try IntentStore(directory: IntentStore.applicationDirectory(), endpoint: transport.configuration.url, sessionID: credentials.sessionID)
            let clock = ServerClock()
            visitIntent = intent; visitClock = clock; visitSession = credentials.sessionID
            stickerWriter?.invalidate()
            stickerWriter = StickerWriter(api: StreetClient(transport: transport, auth: auth, connection: connection, sessionID: credentials.sessionID), store: intent, nfc: PhoneNFCWriter())
            visit = VisitCoordinator(api: StreetClient(transport: transport, auth: auth, connection: connection, sessionID: credentials.sessionID),
                store: intent, serverClock: clock, connection: connection, source: PhoneLocationSource(), nfc: PhoneNFCReader(),
                account: { [weak self] in self?.router.account })
            router.identityChanged = { [weak self] in
                self?.homeWasOpened = false
                self?.stickerWriter?.invalidate(); self?.stickerWriter = nil
                self?.visit?.invalidate(); self?.visit = nil; self?.visitSession = nil
                self?.push?.invalidate(); self?.push = nil; self?.signalSession = nil
                self?.signalTask?.cancel(); self?.signalGeneration = UUID(); self?.signals.reset()
                if let client = self?.realtime { Task { await client.foreground(false) } }
                self?.realtime = nil
                PushDelegate.coordinator = nil
            }
        }
        await visit?.resume()
    }
    func logout() async throws {
        guard let visit, let intent = visitIntent, let clock = visitClock else { return }
        let cleanup = VisitCoordinator(api: visit.api, store: intent, serverClock: clock, connection: connection,
            source: PhoneLocationSource(), nfc: PhoneNFCReader(), automatic: false, account: { nil })
        let coordinator = LogoutCoordinator(auth: auth, intent: intent, connection: connection, clock: clock,
            removePush: {
                let value = try await cleanup.api.call("push_registration", payload: ["action": .string("remove")])
                guard value["registered"] == .bool(false) else { throw ClientFailure.invalidResponse }
            }, exitVisit: { try await cleanup.exit(reason: "logout") })
        try await coordinator.logout(); await router.refresh()
    }
    func api(_ operation: String, _ payload: [String: JSONValue] = [:]) async throws -> JSONValue {
        guard let current = await auth.current() else { throw APIError("unauthorized") }
        return try await StreetClient(transport: transport, auth: auth, connection: connection, sessionID: current.sessionID).call(operation, payload: payload)
    }
    func mapImage(bucket: String, path: String) async throws -> Data {
        let lease = try await auth.authorize()
        var request = URLRequest(url: transport.configuration.url.appendingPathComponent("storage/v1/object/authenticated/\(bucket)/\(path)"))
        request.setValue(transport.configuration.publicKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(lease.token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await transport.session.data(for: request)
        try await auth.validate(lease.generation)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw ClientFailure.invalidResponse }
        return data
    }
    func upload(_ data: Data, avatar: Bool) async throws {
        let jpeg = data
        let prepared = try await api(avatar ? "profile_get" : "street_icon_prepare")
        guard let path = prepared[avatar ? "avatar_upload_path" : "upload_path"].string else { throw ClientFailure.invalidResponse }
        let lease = try await auth.authorize()
        let bucket = avatar ? "avatars" : "street-icons"
        var request = URLRequest(url: transport.configuration.url.appendingPathComponent("storage/v1/object/\(bucket)/\(path)"))
        request.httpMethod = "POST"
        request.setValue(transport.configuration.publicKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(lease.token)", forHTTPHeaderField: "Authorization")
        request.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
        request.setValue("true", forHTTPHeaderField: "x-upsert")
        request.httpBody = jpeg
        let (_, response) = try await transport.session.data(for: request)
        try await auth.validate(lease.generation)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw APIError("request_failed") }
        _ = try await api(avatar ? "profile_avatar_set" : "street_icon_publish", avatar ? ["path": .string(path)] : ["id": prepared["id"]])
        await router.refresh()
    }
}
