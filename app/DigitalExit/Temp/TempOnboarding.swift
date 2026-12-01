import SwiftUI
import PhotosUI
import Observation
import Network

// P-28以降で捨てる検証用。表示文は仕様のキーをそのまま出す。
@MainActor @Observable final class TempOnboarding {
    let transport: HTTPTransport
    let auth: AuthSession
    let router: AccountRouter
    let connection: ConnectionState
    @ObservationIgnored private let networkMonitor = NWPathMonitor()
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
    var authScreen = "welcome"
    var email = ""
    var code = ""
    var name = ""
    var invite = ""
    var age = "under13"
    var guardian = false
    var agreed = false
    var policy: JSONValue = .null
    var errorWord: String?
    var busy = false
    var sentAt: Date?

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
        push?.foreground(homeOpened: router.destination == .home)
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
    var canConsent: Bool { Self.canConsent(age: age, guardian: guardian, agreed: agreed) && policy["version"].string != nil }
    static func canConsent(age: String, guardian: Bool, agreed: Bool) -> Bool {
        agreed && (age == "18_plus" || (age == "13_17" && guardian))
    }
    func api(_ operation: String, _ payload: [String: JSONValue] = [:]) async throws -> JSONValue {
        guard let current = await auth.current() else { throw APIError("unauthorized") }
        return try await StreetClient(transport: transport, auth: auth, connection: connection, sessionID: current.sessionID).call(operation, payload: payload)
    }
    func run(_ work: () async throws -> Void) async {
        guard !busy else { return }
        busy = true; errorWord = nil
        defer { busy = false }
        do { try await work() }
        catch let error as APIError { errorWord = error.word }
        catch { errorWord = error as? ClientFailure == .offline ? "txt.common.offline_write" : "txt.common.failed" }
    }
    func sendCode() async throws {
        if let sentAt, Date().timeIntervalSince(sentAt) < DeviceRules.codeResendInterval { return }
        try await auth.sendCode(email: email)
        sentAt = Date(); authScreen = "auth_code"
    }
    func login() async throws {
        try await auth.login(email: email, code: code)
        code = ""; email = ""; authScreen = "welcome"
        await router.refresh()
    }
    func consent() async throws {
        guard canConsent else { throw APIError("invalid_input") }
        do {
            _ = try await api("consent_accept", ["age_band": .string(age), "guardian_declared": .bool(guardian),
                "policy_version": policy["version"], "terms_accepted": .bool(agreed)])
            await router.refresh()
        } catch let error as APIError where error.word == "version_conflict" {
            agreed = false; policy = try await api("policy_get"); throw error
        }
    }
    func decline() async throws {
        if router.account?.status == .unregistered {
            _ = try await api("consent_decline")
        } else {
            let prepared = try await api("withdraw_prepare")
            _ = try await api("withdraw_confirm", ["ticket": prepared["ticket"]])
        }
        try await auth.clear(); await router.refresh()
    }
    func upload(_ data: Data, avatar: Bool) async throws {
        let jpeg = try TempPhoto.jpeg(data)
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

enum TempPhoto {
    // 新しいビットマップへ描画してメタデータ（GPSを含む）を引き継がない。
    @MainActor static func jpeg(_ data: Data) throws -> Data {
        guard let source = UIImage(data: data), source.size.width > 0, source.size.height > 0 else { throw APIError("invalid_input") }
        let side = min(source.size.width, source.size.height)
        let output = min(side * source.scale, CGFloat(DeviceRules.imageMaxSide))
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        let result = UIGraphicsImageRenderer(size: CGSize(width: output, height: output), format: format).image { context in
            UIColor.white.setFill(); context.fill(CGRect(x: 0, y: 0, width: output, height: output))
            let scale = output / side
            source.draw(in: CGRect(x: (side-source.size.width)*scale/2, y: (side-source.size.height)*scale/2,
                                  width: source.size.width*scale, height: source.size.height*scale))
        }
        guard let jpeg = result.jpegData(compressionQuality: 1), (1...DeviceRules.imageMaxBytes).contains(jpeg.count) else { throw APIError("invalid_input") }
        return jpeg
    }
}

struct TempRootView: View {
    @State private var model: TempOnboarding?
    @State private var failed = false
    var body: some View {
        Group {
            if let model { TempOnboardingView(model: model) }
            else { Text(failed ? "txt.common.failed" : "launch") }
        }.task {
            guard model == nil else { return }
            do { model = try TempOnboarding() } catch { failed = true }
        }
    }
}

struct TempOnboardingView: View {
    @Bindable var model: TempOnboarding
    @Environment(\.scenePhase) private var phase
    @State private var photo: PhotosPickerItem?
    @State private var declining = false
    var body: some View {
        NavigationStack {
            Form {
                Text(model.router.destination.rawValue)
                if let error = model.errorWord ?? model.router.stateKey { Text(error) }
                content
                Button("txt.common.retry") { perform {
                    await model.router.refresh()
                    try await model.resumeVisit()
                    if model.router.destination == .consent { model.policy = try await model.api("policy_get") }
                } }
            }.disabled(model.busy)
        }
        .task { await model.router.start(); try? await model.resumeVisit() }
        .task(id: model.router.destination) {
            photo = nil
            if model.router.destination == .home { try? await model.resumeVisit() }
            await model.notificationsForeground(phase == .active)
            if model.router.destination == .consent {
                await model.run { model.policy = try await model.api("policy_get") }
            }
        }
        .onChange(of: phase) { _, next in
            Task {
                if next == .active { await model.router.foreground(); try? await model.resumeVisit() }
                await model.notificationsForeground(next == .active)
            }
        }
        .onChange(of: model.connection.offline) { previous, next in
            if previous && !next { Task { try? await model.resumeVisit() } }
        }
        .onChange(of: photo) { _, selection in
            guard let selection else { return }
            let avatar = model.router.destination == .setup_avatar
            Task {
                defer { photo = nil }
                await model.run {
                    guard let data = try await selection.loadTransferable(type: Data.self) else { throw APIError("invalid_input") }
                    try await model.upload(data, avatar: avatar)
                }
            }
        }
        .confirmationDialog("txt.consent.decline_member", isPresented: $declining) {
            Button("txt.consent.decline_member", role: .destructive) { perform { try await model.decline() } }
        }
    }
    func perform(_ work: @escaping @MainActor () async throws -> Void) { Task { await model.run(work) } }
    @ViewBuilder var content: some View {
        switch model.router.destination {
        case .welcome, .launch:
            if model.authScreen == "auth_email" {
                TextField("txt.auth.email_placeholder", text: $model.email).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.emailAddress)
                Button("txt.auth.send_code") { perform { try await model.sendCode() } }
            } else if model.authScreen == "auth_code" {
                TextField("auth_code", text: $model.code).keyboardType(.numberPad).textContentType(.oneTimeCode)
                Button("txt.auth.login") { perform { try await model.login() } }
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Button("txt.auth.resend") { perform { try await model.sendCode() } }
                        .disabled(context.date.timeIntervalSince(model.sentAt ?? .distantPast) < DeviceRules.codeResendInterval)
                }
            } else if model.router.destination == .welcome {
                Button("txt.auth.create_account") { model.authScreen = "auth_email" }
                Button("txt.auth.have_account") { model.authScreen = "auth_email" }
            }
        case .consent:
            Picker("txt.consent.title", selection: $model.age) {
                Text("txt.consent.age_under13").tag("under13")
                Text("txt.consent.age_13_17").tag("13_17")
                Text("txt.consent.age_18_plus").tag("18_plus")
            }
            if model.age == "under13" { Text("txt.consent.under13_blocked") }
            Text("txt.consent.age_private")
            Text("txt.consent.meetup_notice")
            Toggle("txt.consent.guardian", isOn: $model.guardian)
            if let url = model.policy["terms_url"].string.flatMap(URL.init(string:)) { Link("txt.consent.read_terms", destination: url) }
            if let url = model.policy["privacy_url"].string.flatMap(URL.init(string:)) { Link("txt.consent.read_privacy", destination: url) }
            Toggle("txt.consent.agree_label", isOn: $model.agreed)
            Button("txt.consent.next") { perform { try await model.consent() } }.disabled(!model.canConsent)
            if model.router.account?.status == .unregistered {
                Button("txt.consent.decline_unregistered") { perform { try await model.decline() } }
            } else { Button("txt.consent.decline_member") { declining = true } }
        case .invite_scan:
            TextField("invite_scan", text: $model.invite).textInputAutocapitalization(.characters).autocorrectionDisabled()
            Button("txt.common.next") { perform {
                _ = try await model.api("invite_accept", ["code": .string(model.invite)])
                await model.router.refresh()
            } }
        case .setup_name:
            TextField("txt.profile.name_placeholder", text: $model.name)
            Button("txt.common.save") { perform {
                _ = try await model.api("profile_save", ["name": .string(model.name)])
                await model.router.refresh()
            } }
        case .setup_avatar, .setup_icon:
            PhotosPicker(selection: $photo, matching: .images) { Text("txt.profile.pick_photo") }
        case .home, .blocked_access:
            if model.router.destination == .home, model.router.account?.isOperator == true, let writer = model.stickerWriter {
                Section("op_stickers") {
                    Button("txt.common.retry") { perform { try await writer.refresh() } }
                    ForEach(writer.stickers) { sticker in
                        Text("\(sticker.name): \(sticker.state)")
                        Button("txt.op.write_reason") { perform { await writer.write(sticker); try await writer.refresh() } }
                            .disabled(writer.busy || ["suspended", "replaced"].contains(sticker.state))
                    }
                    if let key = writer.messageKey { Text(key) }
                }.task { try? await writer.refresh() }
            }
            if let visit = model.visit {
                Text(visit.state.rawValue)
                if let entry = visit.entryState { Text(entry) }
                if let message = visit.messageKey { Text(message) }
                Text("txt.entry.count_format: \(visit.visitCount)")
                Toggle("map.act.entry_switch", isOn: Binding(get: { visit.showsJoined }, set: { value in
                    Task { if value { await visit.enter() } else { try? await visit.exit() } }
                }))
                Toggle("cmp.ghost_toggle", isOn: Binding(get: { visit.ghost }, set: { value in
                    Task { await visit.selectGhost(value) }
                }))
                Button("txt.common.logout") { perform { try await model.logout() } }
            }
            if let account = model.router.account {
                Text("status: \(account.status.rawValue)")
                Text("operator: \(String(account.isOperator))")
                Text("review: \(String(account.review))")
                Text("consented: \(String(account.consented))")
                Text("restricted_until: \(account.restrictedUntil.map { $0.ISO8601Format() } ?? "null")")
                Text("missing: \(account.missing.map(\.rawValue).joined(separator: ","))")
                Text("hidden_images: \(account.hiddenImages.map(\.rawValue).joined(separator: ","))")
            }
        case .welcome_done: Text("txt.setup.done_message")
        }
    }
}
