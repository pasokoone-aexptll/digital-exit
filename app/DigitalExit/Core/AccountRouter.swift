import Foundation
import Observation

struct AccountAccess: Sendable, Equatable {
    enum Status: String, Sendable { case unregistered, consent_required, setup_required, active, suspended, withdrawn }
    enum Missing: String, Sendable, CaseIterable { case name, avatar, street_icon }
    let status: Status
    let missing: [Missing]
    let consented: Bool
    let restrictedUntil: Date?
    let isOperator: Bool
    let review: Bool
    let hiddenImages: [Missing]

    init(_ value: JSONValue) throws {
        guard let status = value["status"].string.flatMap(Status.init(rawValue:)),
              case .bool(let consented) = value["consented"],
              case .bool(let isOperator) = value["operator"],
              case .bool(let review) = value["review"],
              case .array(let hidden) = value["hidden_images"] else { throw ClientFailure.invalidResponse }
        let missing: [Missing]
        if status == .setup_required {
            guard case .array(let values) = value["missing"] else { throw ClientFailure.invalidResponse }
            missing = values.compactMap { $0.string.flatMap(Missing.init(rawValue:)) }
            guard !missing.isEmpty, missing.count == values.count,
                  Missing.allCases.filter({ missing.contains($0) }) == missing else { throw ClientFailure.invalidResponse }
        } else { missing = [] }
        let images = hidden.compactMap { $0.string.flatMap(Missing.init(rawValue:)) }
        guard images.count == hidden.count, !images.contains(.name) else { throw ClientFailure.invalidResponse }
        let restricted = ServerClock.date(value["restricted_until"])
        guard value["restricted_until"] == .null || restricted != nil else { throw ClientFailure.invalidResponse }
        self.status = status; self.missing = missing; self.consented = consented
        restrictedUntil = restricted; self.isOperator = isOperator; self.review = review; hiddenImages = images
    }
}

// 画面の実装は、このキーと account の値を読む。表示文は持たない。
@MainActor @Observable final class AccountRouter {
    enum Destination: String, Sendable { case launch, welcome, consent, invite_scan, setup_name, setup_avatar, setup_icon, welcome_done, blocked_access, home }
    private(set) var destination: Destination = .launch
    private(set) var account: AccountAccess?
    private(set) var stateKey: String?
    @ObservationIgnored var identityChanged: (@MainActor () -> Void)?
    @ObservationIgnored private let auth: AuthSession
    @ObservationIgnored private let connection: ConnectionState
    @ObservationIgnored private let makeAPI: @MainActor (UUID) -> any StreetCalling
    @ObservationIgnored private let sleep: @Sendable (TimeInterval) async throws -> Void
    @ObservationIgnored private var generation: UUID?
    @ObservationIgnored private var requestID = UUID()
    @ObservationIgnored private var welcomeTask: Task<Void, Never>?
    @ObservationIgnored private var welcomeID = UUID()

    init(auth: AuthSession, connection: ConnectionState,
         sleep: @escaping @Sendable (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0)) },
         makeAPI: @escaping @MainActor (UUID) -> any StreetCalling) {
        self.auth = auth; self.connection = connection; self.sleep = sleep; self.makeAPI = makeAPI
    }

    func start() async {
        await auth.observeIdentity { [weak self] generation in
            guard let self else { return }
            self.reset(generation: generation)
            if await self.auth.current() == nil { self.destination = .welcome }
        }
        connection.membershipRequired = { [weak self] generation in
            guard let self, generation == (await self.auth.identityGeneration()) else { return }
            await self.refresh()
        }
        await refresh()
    }
    func foreground() async { await refresh() }
    func accountSignal() async { await refresh() }
    // ログイン・同意・初期設定の操作が成功したあとも、この入口で取り直す。
    func refresh() async {
        let expected = await auth.identityGeneration()
        if generation != expected { reset(generation: expected) }
        let id = UUID(); requestID = id
        guard let credentials = await auth.current() else {
            guard requestID == id else { return }
            destination = .welcome; return
        }
        do {
            let value = try await makeAPI(credentials.sessionID).call("account_access", payload: [:])
            try await auth.validate(expected)
            guard requestID == id else { return }
            let next = try AccountAccess(value)
            let previous = account?.status
            account = next; stateKey = nil
            switch next.status {
            case .unregistered: move(next.consented ? .invite_scan : .consent)
            case .consent_required: move(.consent)
            case .setup_required:
                switch next.missing.first! {
                case .name: move(.setup_name)
                case .avatar: move(.setup_avatar)
                case .street_icon: move(.setup_icon)
                }
            case .suspended, .withdrawn: move(.blocked_access)
            case .active:
                if previous == .setup_required { showWelcome(generation: expected) }
                else if destination != .welcome_done { move(.home) }
            }
        } catch {
            guard (try? await auth.validate(expected)) != nil, requestID == id else { return }
            if let error = error as? APIError, error.word == "unauthorized" {
                do { try await auth.clear(expectedGeneration: expected) }
                catch { stateKey = "st.offline" }
            } else if !(error is CancellationError), error as? ClientFailure != .staleSession {
                stateKey = "st.offline"
            }
        }
    }
    func finishWelcome() {
        guard destination == .welcome_done, account?.status == .active else { return }
        move(.home)
    }
    private func reset(generation: UUID) {
        identityChanged?()
        self.generation = generation; requestID = UUID(); account = nil; stateKey = nil
        move(.launch)
        // 呼び出し元はログインなどの完了後に refresh() する。古い画面は即座に閉じる。
    }
    private func move(_ destination: Destination) {
        welcomeTask?.cancel(); welcomeTask = nil; welcomeID = UUID()
        self.destination = destination
    }
    private func showWelcome(generation: UUID) {
        move(.welcome_done)
        let id = welcomeID
        welcomeTask = Task { [weak self, sleep, auth] in
            do {
                try await sleep(DeviceRules.welcomeDuration)
                try Task.checkCancellation()
                try await auth.validate(generation)
                guard let self, self.welcomeID == id, self.destination == .welcome_done else { return }
                self.move(.home)
            } catch { }
        }
    }
}
