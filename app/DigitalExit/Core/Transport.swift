import Foundation
import Observation

// spec/03 §1-1・§1-10、spec/04 §0 の値はここだけに置く。
enum DeviceRules {
    // spec/03 §1-7。取得済みのお知らせにもサーバー時刻で同じ期限を適用する。
    static let notificationLifetime: TimeInterval = 7 * 24 * 60 * 60
    static let pushTimeout: TimeInterval = 20
    static let realtimeRetry: [TimeInterval] = [1, 2, 5, 10]
    static let realtimeHeartbeat: TimeInterval = 25
    static let codeResendInterval: TimeInterval = 60
    static let imageMaxSide = 512
    static let imageMaxBytes = 2_097_152
    static let welcomeDuration: TimeInterval = 10
    static let timeout: TimeInterval = 12
    static let refreshLead: TimeInterval = 60
    static let clockSamples = 3
    static let maximumRoundTrip: TimeInterval = 2
    static let clockInterval: TimeInterval = 15 * 60
    static let clockDrift: TimeInterval = 2
    static let retryInitial: TimeInterval = 5
    static let retryMaximum: TimeInterval = 30
    static let payloadLimit = 16384
    static let errorWordLimit = 60
}

enum JSONValue: Codable, Sendable, Equatable {
    case object([String: JSONValue]), array([JSONValue]), string(String), number(Double), bool(Bool), null
    init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode([String: JSONValue].self) { self = .object(v) }
        else { self = .array(try c.decode([JSONValue].self)) }
    }
    func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .object(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .string(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .bool(let v): try c.encode(v)
        case .null: try c.encodeNil()
        }
    }
    subscript(_ key: String) -> JSONValue { if case .object(let v) = self { return v[key] ?? .null }; return .null }
    var string: String? { if case .string(let v) = self { return v }; return nil }
    var number: Double? { if case .number(let v) = self { return v }; return nil }
    var bool: Bool { self == .bool(true) }
    static func id(_ id: UUID) -> Self { .string(id.uuidString.lowercased()) }
}

struct APIError: Error, Equatable, Sendable {
    let word: String
    let status: Int?
    // Auth の識別語を失わず、既存の401→unauthorizedというセッション処理も維持する。
    let authCode: String?
    init(_ word: String, status: Int? = nil, authCode: String? = nil) {
        self.word = word; self.status = status; self.authCode = authCode
    }
    static func authResponse(status: Int, body: JSONValue) -> Self {
        let word = body["error_code"].string ?? ""
        let valid = !word.isEmpty && word.utf8.count <= DeviceRules.errorWordLimit && word.utf8.allSatisfy { (97...122).contains($0) || $0 == 95 }
        let code = valid ? word : "request_failed"
        return Self(status == 401 ? "unauthorized" : code, status: status, authCode: code)
    }
    static func response(status: Int, body: JSONValue) -> Self {
        if status == 401 { return Self("unauthorized", status: status) }
        let word = body["message"].string ?? ""
        let valid = !word.isEmpty && word.utf8.count <= DeviceRules.errorWordLimit && word.utf8.allSatisfy { (97...122).contains($0) || $0 == 95 }
        return Self(valid ? word : "request_failed", status: status)
    }
}

enum ClientFailure: Error, Equatable { case offline, staleSession, invalidConfiguration, storage, invalidResponse, busy }

@MainActor @Observable final class ConnectionState {
    var offline = false
    @ObservationIgnored var membershipRequired: (@MainActor @Sendable (UUID) async -> Void)?
    var stateKey: String? { offline ? "st.offline" : nil }
    var writeMessageKey: String? { offline ? "txt.common.offline_write" : nil }
}

struct BackendConfiguration: Sendable {
    let url: URL
    let publicKey: String
    init(url: URL, publicKey: String) { self.url = url; self.publicKey = publicKey }
    init(bundle: Bundle = .main) throws {
        guard let text = bundle.object(forInfoDictionaryKey: "SupabaseURL") as? String,
              let url = URL(string: text), ["http", "https"].contains(url.scheme), url.host != nil,
              let key = bundle.object(forInfoDictionaryKey: "SupabasePublicKey") as? String, !key.isEmpty else {
            throw ClientFailure.invalidConfiguration
        }
        self.init(url: url, publicKey: key)
    }
}

// 通信の本文・URL・エラーの説明をログに渡す API を設けない。
struct HTTPTransport: Sendable {
    let configuration: BackendConfiguration
    let session: URLSession
    static func disableCaches() {
        URLCache.shared.removeAllCachedResponses()
        URLCache.shared.memoryCapacity = 0
        URLCache.shared.diskCapacity = 0
        URLCache.shared = URLCache(memoryCapacity: 0, diskCapacity: 0, diskPath: nil)
    }
    static func sessionConfiguration() -> URLSessionConfiguration {
        let c = URLSessionConfiguration.ephemeral
        c.urlCache = nil
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.timeoutIntervalForRequest = DeviceRules.timeout
        c.timeoutIntervalForResource = DeviceRules.timeout
        c.httpCookieStorage = nil
        return c
    }
    init(configuration: BackendConfiguration, session: URLSession? = nil) {
        self.configuration = configuration
        self.session = session ?? URLSession(configuration: Self.sessionConfiguration())
    }
    func request(_ path: String, method: String = "POST", query: [URLQueryItem] = [], body: JSONValue = .object([:]), token: String? = nil) async throws -> JSONValue {
        var components = URLComponents(url: configuration.url.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { components.queryItems = query }
        var request = URLRequest(url: components.url!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: DeviceRules.timeout)
        request.httpMethod = method
        request.setValue(configuration.publicKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if method != "GET" { request.httpBody = try JSONEncoder().encode(body) }
        let data: Data
        let response: URLResponse
        do { (data, response) = try await session.data(for: request) }
        catch is CancellationError { throw CancellationError() }
        catch { throw ClientFailure.offline }
        guard let http = response as? HTTPURLResponse else { throw ClientFailure.invalidResponse }
        let value = (try? JSONDecoder().decode(JSONValue.self, from: data)) ?? .null
        guard (200..<300).contains(http.statusCode) else {
            throw path.hasPrefix("auth/v1/")
                ? APIError.authResponse(status: http.statusCode, body: value)
                : APIError.response(status: http.statusCode, body: value)
        }
        if data.isEmpty { return .object([:]) }
        guard case .object = value else { throw ClientFailure.invalidResponse }
        return value
    }
}

protocol StreetCalling: Sendable {
    func call(_ operation: String, payload: [String: JSONValue]) async throws -> JSONValue
}

struct StreetClient: StreetCalling {
    let transport: HTTPTransport
    let auth: AuthSession
    let connection: ConnectionState
    let sessionID: UUID
    func call(_ operation: String, payload: [String: JSONValue] = [:]) async throws -> JSONValue {
        guard try JSONEncoder().encode(JSONValue.object(payload)).count <= DeviceRules.payloadLimit else { throw APIError("invalid_input") }
        let expected = await auth.identityGeneration()
        do {
            let lease = try await auth.authorize()
            guard lease.generation == expected else { throw ClientFailure.staleSession }
            guard await auth.current()?.sessionID == sessionID else { throw ClientFailure.staleSession }
            let result: JSONValue
            do {
                result = try await request(operation, payload: payload, token: lease.token)
            } catch let error as APIError where error.word == "unauthorized" {
                try await auth.validate(expected)
                let renewed: AuthSession.Lease
                do { renewed = try await auth.authorize(forceRefresh: true) }
                catch {
                    try await auth.validate(expected)
                    try await auth.clear(expectedGeneration: expected)
                    throw ClientFailure.staleSession
                }
                guard renewed.generation == expected else { throw ClientFailure.staleSession }
                do { result = try await request(operation, payload: payload, token: renewed.token) }
                catch let failure as APIError where failure.word == "unauthorized" {
                    try await auth.validate(expected)
                    try await auth.clear(expectedGeneration: expected)
                    throw ClientFailure.staleSession
                }
            }
            try await auth.validate(lease.generation)
            await MainActor.run { connection.offline = false }
            return result
        } catch {
            // clear() が世代を進めた場合も、呼び出し元には古い応答を渡さない。
            try await auth.validate(expected)
            if let failure = error as? APIError, failure.word == "unauthorized" {
                try await auth.clear(expectedGeneration: expected)
                throw ClientFailure.staleSession
            }
            if let failure = error as? APIError, failure.word == "membership_required", operation != "account_access" {
                await connection.membershipRequired?(expected)
                try await auth.validate(expected)
            }
            if error as? ClientFailure == .offline { await MainActor.run { connection.offline = true } }
            throw error
        }
    }
    private func request(_ operation: String, payload: [String: JSONValue], token: String) async throws -> JSONValue {
        try await transport.request("rest/v1/rpc/street_api", body: .object(["operation": .string(operation), "payload": .object(payload)]), token: token)
    }
}
