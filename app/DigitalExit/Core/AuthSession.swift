import Foundation
import Security

struct LoginCredentials: Codable, Sendable, Equatable {
    let accessToken: String
    let refreshToken: String
    let expiresAt: Date
    let user: UUID
    let sessionID: UUID
    let review: Bool
    static func parse(_ value: JSONValue, review: Bool) throws -> Self {
        guard let access = value["access_token"].string, let refresh = value["refresh_token"].string,
              let expiry = value["expires_at"].number,
              let user = value["user"]["id"].string.flatMap(UUID.init(uuidString:)) else { throw ClientFailure.invalidResponse }
        let parts = access.split(separator: ".")
        guard parts.count == 3 else { throw ClientFailure.invalidResponse }
        var encoded = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        encoded += String(repeating: "=", count: (4 - encoded.count % 4) % 4)
        guard let data = Data(base64Encoded: encoded), let claims = try? JSONDecoder().decode(JSONValue.self, from: data),
              let session = claims["session_id"].string.flatMap(UUID.init(uuidString:)) else { throw ClientFailure.invalidResponse }
        return Self(accessToken: access, refreshToken: refresh, expiresAt: Date(timeIntervalSince1970: expiry), user: user, sessionID: session, review: review)
    }
}

protocol CredentialStore: Sendable {
    func read() throws -> LoginCredentials?
    func write(_ credentials: LoginCredentials) throws
    func remove() throws
}

protocol KeychainAccess: Sendable {
    func read(_ query: [String: Any]) -> (OSStatus, Data?)
    func update(_ query: [String: Any], attributes: [String: Any]) -> OSStatus
    func add(_ query: [String: Any]) -> OSStatus
    func delete(_ query: [String: Any]) -> OSStatus
}
struct SystemKeychain: KeychainAccess {
    func read(_ query: [String: Any]) -> (OSStatus, Data?) {
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        return (status, result as? Data)
    }
    func update(_ query: [String: Any], attributes: [String: Any]) -> OSStatus { SecItemUpdate(query as CFDictionary, attributes as CFDictionary) }
    func add(_ query: [String: Any]) -> OSStatus { SecItemAdd(query as CFDictionary, nil) }
    func delete(_ query: [String: Any]) -> OSStatus { SecItemDelete(query as CFDictionary) }
}
struct KeychainCredentials: CredentialStore {
    let service: String
    var access: any KeychainAccess = SystemKeychain()
    private var query: [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "login"] }
    func read() throws -> LoginCredentials? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        let (status, result) = access.read(q)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result else { throw ClientFailure.storage }
        return try JSONDecoder().decode(LoginCredentials.self, from: data)
    }
    func write(_ credentials: LoginCredentials) throws {
        guard !credentials.review else { throw ClientFailure.storage }
        let attributes: [String: Any] = [kSecValueData as String: try JSONEncoder().encode(credentials), kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let status = access.update(query, attributes: attributes)
        if status == errSecItemNotFound {
            guard access.add(query.merging(attributes) { _, new in new }) == errSecSuccess else { throw ClientFailure.storage }
        } else if status != errSecSuccess { throw ClientFailure.storage }
    }
    func remove() throws {
        let status = access.delete(query)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw ClientFailure.storage }
    }
}

actor AuthSession {
    struct Lease: Sendable { let token: String; let generation: UUID }
    let transport: HTTPTransport
    let store: any CredentialStore
    private var credentials: LoginCredentials?
    private var generation = UUID()
    private var identityObserver: (@MainActor @Sendable (UUID) async -> Void)?
    func observeIdentity(_ observer: @escaping @MainActor @Sendable (UUID) async -> Void) { identityObserver = observer }
    private func notifyIdentity() async { await identityObserver?(generation) }
    private var tokenObserver: (@Sendable (String) async -> Void)?
    func observeToken(_ observer: (@Sendable (String) async -> Void)?) { tokenObserver = observer }
    private var refresh: (UUID, Task<LoginCredentials, Error>)?
    private let now: @Sendable () -> Date
    init(transport: HTTPTransport, store: any CredentialStore, now: @escaping @Sendable () -> Date = { Date() }) throws {
        self.transport = transport; self.store = store; self.now = now
        self.credentials = try store.read()
    }
    func current() -> LoginCredentials? { credentials }
    func identityGeneration() -> UUID { generation }
    func beginIdentityChange() async {
        generation = UUID(); refresh?.1.cancel(); refresh = nil
        await notifyIdentity()
    }
    func validate(_ expected: UUID) throws { guard expected == generation else { throw ClientFailure.staleSession } }
    func install(_ next: LoginCredentials) async throws {
        if next.review { try store.remove() } else { try store.write(next) }
        generation = UUID(); refresh?.1.cancel(); refresh = nil; credentials = next
        await notifyIdentity()
    }
    func clear(expectedGeneration: UUID? = nil) async throws {
        if let expectedGeneration { try validate(expectedGeneration) }
        try store.remove()
        generation = UUID(); refresh?.1.cancel(); refresh = nil; credentials = nil
        await notifyIdentity()
    }
    func authorize(forceRefresh: Bool = false) async throws -> Lease {
        guard let current = credentials else { throw APIError("unauthorized") }
        let expected = generation
        if forceRefresh || current.expiresAt.timeIntervalSince(now()) < DeviceRules.refreshLead {
            let task: Task<LoginCredentials, Error>
            let id: UUID
            if let pending = refresh { id = pending.0; task = pending.1 }
            else {
                id = UUID()
                task = Task { [transport] in
                    let value = try await transport.request("auth/v1/token", query: [URLQueryItem(name: "grant_type", value: "refresh_token")], body: .object(["refresh_token": .string(current.refreshToken)]))
                    return try LoginCredentials.parse(value, review: current.review)
                }
                refresh = (id, task)
            }
            do {
                let next = try await task.value
                try validate(expected)
                guard next.user == current.user, next.sessionID == current.sessionID else { throw ClientFailure.staleSession }
                if refresh?.0 == id {
                    if !next.review { try store.write(next) }
                    credentials = next; refresh = nil
                    await tokenObserver?(next.accessToken)
                }
            } catch {
                try validate(expected)
                if refresh?.0 == id { refresh = nil }
                // ログインの利用者が消えたとき（本番のデータを初めに戻したなど）、更新の鍵が見つからず 400 で返る
                // （手元の Supabase で見た：error_code refresh_token_not_found）。401 と同じく、ログインし直しにする。
                if let failure = error as? APIError, failure.authCode == "refresh_token_not_found" {
                    throw APIError("unauthorized", status: failure.status, authCode: failure.authCode)
                }
                throw error
            }
        }
        try validate(expected)
        return Lease(token: credentials!.accessToken, generation: expected)
    }
    func sendCode(email: String) async throws {
        let expected = generation
        _ = try await transport.request("auth/v1/otp", body: .object(["email": .string(email), "create_user": .bool(true)]))
        try validate(expected)
    }
    func login(email: String, code: String) async throws {
        try await signIn(path: "auth/v1/verify", query: [], body: ["email": .string(email), "token": .string(code), "type": .string("email")], review: false)
    }
    func loginReview(email: String, password: String) async throws {
        try await signIn(path: "auth/v1/token", query: [URLQueryItem(name: "grant_type", value: "password")], body: ["email": .string(email), "password": .string(password)], review: true)
    }
    private func signIn(path: String, query: [URLQueryItem], body: [String: JSONValue], review: Bool) async throws {
        generation = UUID(); refresh?.1.cancel(); refresh = nil
        let expected = generation
        await notifyIdentity()
        let value = try await transport.request(path, query: query, body: .object(body))
        try validate(expected)
        try await install(LoginCredentials.parse(value, review: review))
    }
    func user() async throws -> JSONValue {
        let lease = try await authorize()
        let value = try await transport.request("auth/v1/user", method: "GET", token: lease.token)
        try validate(lease.generation)
        return value
    }
    func changeEmail(_ email: String) async throws {
        let lease = try await authorize()
        _ = try await transport.request("auth/v1/user", method: "PUT", body: .object(["email": .string(email)]), token: lease.token)
        try validate(lease.generation)
    }
    func verifyEmailChange(email: String, code: String) async throws {
        let lease = try await authorize()
        let result = try await transport.request("auth/v1/verify", body: .object(["email": .string(email), "token": .string(code), "type": .string("email_change")]), token: lease.token)
        try validate(lease.generation)
        // 最初のコードの答えはセッションを含まない。両方がそろった時だけ更新する。
        if result["access_token"].string != nil {
            let next = try LoginCredentials.parse(result, review: credentials!.review)
            guard next.user == credentials?.user else { throw ClientFailure.staleSession }
            // email_change の verify は別のセッションを発行する場合もある。
            // 元のログインは有効なので、滞在と受付を結び付けたセッションを保つ。
            if next.sessionID == credentials?.sessionID {
                if !next.review { try store.write(next) }; credentials = next
                await tokenObserver?(next.accessToken)
            }
        }
    }
    func serverLogout() async throws {
        let lease = try await authorize()
        _ = try await transport.request("auth/v1/logout", query: [URLQueryItem(name: "scope", value: "local")], token: lease.token)
        try validate(lease.generation)
    }
}
