import Foundation
import Testing
import SwiftUI
@testable import DigitalExit

private final class P29Protocol: URLProtocol, @unchecked Sendable {
    static let lock = NSLock()
    nonisolated(unsafe) static var response: JSONValue = .object([:])
    nonisolated(unsafe) static var status = 200
    nonisolated(unsafe) static var requests: [URLRequest] = []
    static func reset(_ response: JSONValue = .object([:]), status: Int = 200) {
        lock.withLock { self.response = response; self.status = status; requests = [] }
    }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let (status, body) = Self.lock.withLock {
            Self.requests.append(request); return (Self.status, Self.response)
        }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: try! JSONEncoder().encode(body))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
private final class P29Store: CredentialStore, @unchecked Sendable {
    let lock = NSLock()
    private var value: LoginCredentials?
    private var writes = 0
    var writeCount: Int { lock.withLock { writes } }
    func read() -> LoginCredentials? { lock.withLock { value } }
    func write(_ credentials: LoginCredentials) { lock.withLock { value = credentials; writes += 1 } }
    func remove() { lock.withLock { value = nil } }
}

@Suite(.serialized) @MainActor struct P29AuthTests {
    private func fixture(_ status: String = "active", consented: Bool = true, missing: [String] = [], now: @escaping () -> TimeInterval = { 0 }) throws
        -> (AuthPresentation, AuthSession, AccountRouter, ConnectionState, AccountServer, P29Store) {
        let c = HTTPTransport.sessionConfiguration(); c.protocolClasses = [P29Protocol.self]
        let transport = HTTPTransport(configuration: BackendConfiguration(url: URL(string: "https://example.invalid")!, publicKey: ""), session: URLSession(configuration: c))
        let store = P29Store(); let auth = try AuthSession(transport: transport, store: store)
        let connection = ConnectionState()
        let api = AccountServer(P20AccountTests.value(status, consented: consented, missing: missing))
        let router = AccountRouter(auth: auth, connection: connection, makeAPI: { _ in api })
        return (AuthPresentation(auth: auth, router: router, connection: connection, now: now), auth, router, connection, api, store)
    }
    func successfulLogin() throws {
        // 合成トークン。実際の署名・資格情報は使わない。
        let claims = try JSONEncoder().encode(JSONValue.object(["session_id": .id(UUID())])).base64EncodedString()
        P29Protocol.reset(.object(["access_token": .string("e30." + claims + ".x"), "refresh_token": .string(""),
            "expires_at": .number(Date.distantFuture.timeIntervalSince1970), "user": .object(["id": .id(UUID())])]))
    }
    @Test func authErrorWordsPreservedAndRPCUnchanged() {
        for word in ["otp_expired", "email_address_invalid", "over_email_send_rate_limit", String(repeating: "a", count: DeviceRules.errorWordLimit)] {
            let body = JSONValue.object(["error_code": .string(word), "message": .string("rpc_error")])
            #expect(APIError.authResponse(status: 401, body: body).authCode == word)
            #expect(APIError.authResponse(status: 401, body: body).word == "unauthorized")
            #expect(APIError.response(status: 422, body: body).word == "rpc_error")
            #expect(APIError.response(status: 401, body: body).word == "unauthorized")
        }
        for word in ["", "Invalid", "a1", "a\n", String(repeating: "a", count: DeviceRules.errorWordLimit + 1)] {
            #expect(APIError.authResponse(status: 422, body: .object(["error_code": .string(word)])).word == "request_failed")
        }
        #expect(APIError.authResponse(status: 422, body: .object(["message": .string("otp_expired")])).word == "request_failed")
    }
    @Test func transportUsesAuthErrorPath() async throws {
        let (_, auth, _, _, _, _) = try fixture()
        P29Protocol.reset(.object(["error_code": .string("email_address_invalid"), "message": .string("not_for_auth")]), status: 422)
        do { try await auth.sendCode(email: "test@example.com"); Issue.record("Expected Auth error") }
        catch let error as APIError { #expect(error.word == "email_address_invalid" && error.status == 422) }
        do { _ = try await auth.transport.request("rest/v1/rpc/street_api"); Issue.record("Expected RPC error") }
        catch let error as APIError { #expect(error.word == "not_for_auth") }
    }
    @Test func failureCategories() {
        let rows: [(String, AuthFailure.Operation, String)] = [
            ("otp_expired", .verify, "txt.auth.code_wrong"), ("email_address_invalid", .send, "txt.auth.email_invalid"),
            ("validation_failed", .send, "txt.auth.email_invalid"), ("validation_failed", .verify, "txt.common.failed"),
            ("over_email_send_rate_limit", .send, "txt.common.rate_limited"), ("over_request_rate_limit", .send, "txt.common.rate_limited"),
            ("invalid_credentials", .review, "txt.auth.review_failed"), ("future_word", .verify, "txt.common.failed"),
            ("email_exists", .send, "txt.common.failed")]
        for (word, operation, key) in rows { #expect(AuthFailure.copy(APIError(word), operation: operation).key == key) }
        #expect(AuthFailure.copy(APIError.authResponse(status: 401, body: .object(["error_code": .string("otp_expired")])), operation: .verify).key == "txt.auth.code_wrong")
        #expect(AuthFailure.copy(ClientFailure.offline, operation: .review).key == "txt.auth.review_failed")
        #expect(AuthFailure.copy(ClientFailure.offline, operation: .send).key == "txt.common.offline_write")
    }
    @Test func bothChoicesSendSameOTPWithoutDisclosingAccount() async throws {
        for create in [true, false] {
            P29Protocol.reset()
            let (flow, _, _, _, api, _) = try fixture()
            flow.choose(create: create); flow.email = "test@example.com"
            await flow.send()
            #expect(flow.screen == .code && !flow.registeredNotice)
            #expect(await api.calls == 0)
            let requests = P29Protocol.lock.withLock { P29Protocol.requests }
            #expect(requests.count == 1 && requests[0].url?.path == "/auth/v1/otp")
            let body = try P19CoreTests().body(requests[0])
            #expect(body["create_user"] == .bool(true) && body["email"] == .string("test@example.com"))
        }
    }
    @Test func resendBoundaryAndChangingEmailDoesNotBypassWait() async throws {
        var time: TimeInterval = 0
        P29Protocol.reset()
        let (flow, _, _, _, _, _) = try fixture(now: { time })
        flow.choose(create: true); flow.email = "test@example.com"; await flow.send()
        #expect(flow.remaining == Int(DeviceRules.codeResendInterval))
        time = DeviceRules.codeResendInterval - 0.001
        await flow.send(); #expect(P29Protocol.lock.withLock { P29Protocol.requests.count } == 1)
        flow.changeEmail(); flow.back(); flow.choose(create: false)
        await flow.send(); #expect(flow.remaining == 1)
        time = DeviceRules.codeResendInterval
        await flow.send(); #expect(P29Protocol.lock.withLock { P29Protocol.requests.count } == 2)
    }
    @Test func sixthDigitAutomaticallyVerifiesAndRoutes() async throws {
        try successfulLogin()
        let (flow, _, router, _, _, _) = try fixture()
        await router.start(); flow.choose(create: false)
        flow.email = "test@example.com"
        await flow.editCode(String(repeating: "1", count: AuthRules.codeDigits - 1))
        #expect(P29Protocol.lock.withLock { P29Protocol.requests.isEmpty })
        await flow.editCode(String(repeating: "1", count: AuthRules.codeDigits))
        #expect(router.destination == .home && !flow.formVisible && !flow.registeredNotice)
        #expect(flow.email.isEmpty && flow.code.isEmpty)
        #expect(P29Protocol.lock.withLock { P29Protocol.requests.first?.url?.path } == "/auth/v1/verify")
    }
    @Test func registeredNoticeAndEveryDestination() async throws {
        for (status, consented, missing, destination) in P20AccountTests.rows {
            try successfulLogin()
            let (flow, _, router, _, _, _) = try fixture(status, consented: consented, missing: missing)
            await router.start(); flow.choose(create: true)
            await flow.editCode(String(repeating: "1", count: AuthRules.codeDigits))
            #expect(router.destination == destination)
            #expect(flow.registeredNotice == (status != "unregistered"))
        }
        #expect(!Copy("txt.auth.already_registered").text.hasPrefix("txt."))
    }
    @Test func accountLookupOfflineRetryKeepsPendingCreateNotice() async throws {
        try successfulLogin()
        let (flow, _, router, _, api, _) = try fixture()
        await router.start(); await api.fail(.offline); flow.choose(create: true)
        await flow.editCode(String(repeating: "1", count: AuthRules.codeDigits))
        #expect(router.destination == .launch && router.stateKey == "st.offline" && !flow.formVisible)
        await api.fail(nil); await router.refresh(); flow.accountUpdated()
        #expect(router.destination == .home && flow.registeredNotice)
    }
    @Test func wrongCodeCanBeEditedAndRetried() async throws {
        P29Protocol.reset(.object(["error_code": .string("otp_expired")]), status: 403)
        let (flow, _, router, _, _, _) = try fixture()
        await router.start(); flow.choose(create: false)
        await flow.editCode(String(repeating: "1", count: AuthRules.codeDigits))
        #expect(flow.error?.key == "txt.auth.code_wrong" && !flow.busy)
        await flow.editCode("")
        try successfulLogin(); await flow.editCode(String(repeating: "2", count: AuthRules.codeDigits))
        #expect(router.destination == .home)
    }
    @Test func reviewSessionNeverWrittenToStoreAndInputCleared() async throws {
        try successfulLogin()
        let (flow, auth, router, _, _, store) = try fixture()
        await router.start(); flow.chooseReview(); flow.email = "review@example.com"
        flow.password = String(repeating: "x", count: 8)
        await flow.loginReview()
        #expect(router.destination == .home)
        #expect(await auth.current()?.review == true)
        #expect(store.writeCount == 0 && store.read() == nil)
        #expect(flow.email.isEmpty && flow.password.isEmpty)
    }
    @Test func offlineWritesDoNotSendOrAutomaticallyRetry() async throws {
        P29Protocol.reset()
        let (flow, _, _, connection, _, _) = try fixture()
        connection.offline = true; flow.choose(create: true); await flow.send()
        #expect(flow.error?.key == "txt.common.offline_write")
        connection.offline = false
        #expect(P29Protocol.lock.withLock { P29Protocol.requests.isEmpty })
    }
    @Test func logoutCancelAndOfflineLeaveSessionAlone() async {
        let model = BlockedPresentation(); var calls = 0
        model.askLogout(offline: false); model.cancelLogout()
        await model.confirmLogout(offline: false) { calls += 1 }
        #expect(calls == 0)
        model.askLogout(offline: true)
        #expect(!model.confirmingLogout && model.error?.key == "txt.common.offline_write")
        model.askLogout(offline: false)
        await model.confirmLogout(offline: true) { calls += 1 }
        #expect(calls == 0 && model.error?.key == "txt.common.offline_write")
        model.askLogout(offline: false)
        await model.confirmLogout(offline: false) { calls += 1; throw ClientFailure.offline }
        #expect(calls == 1 && model.error?.key == "txt.common.offline_write")
    }
    @Test func sharedLoadStatesPreserveContentAndEmpty() {
        var state = LoadPresentation<Int>.ready(1); state.failed()
        #expect(state.stateKey == "st.offline" && state.value == 1)
        var empty = LoadPresentation<Int>.empty(Copy("txt.common.failed")); empty.failed()
        #expect(empty.stateKey == "st.offline")
        #expect(LoadPresentation<Int>.loading.stateKey == "st.loading")
        #expect(LoadPresentation<Int>.error(Copy("txt.common.failed")).stateKey == "st.error")
    }
    @Test func actionLabelsResolveFromCanonicalCopy() {
        for key in ["txt.auth.create_account", "txt.auth.have_account", "txt.auth.review_entry", "txt.auth.send_code",
                    "txt.auth.resend", "txt.auth.change_email", "txt.auth.login", "txt.common.back", "txt.common.logout", "txt.account.delete"] {
            #expect(!Copy(key).text.isEmpty && Copy(key).text != key)
        }
    }
}
