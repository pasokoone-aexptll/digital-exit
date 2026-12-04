import Foundation
import Testing
@testable import DigitalExit

@MainActor struct P34bSafetyTests {
    let person: JSONValue = .object(["id": .string("other"), "name": .string("sample"), "avatar_path": .string("image"), "avatar_version": .number(7)])
    func safety(offline: @escaping () -> Bool = { false }, api: @escaping (String, [String: JSONValue]) async throws -> JSONValue = { _, _ in .null }) -> SafetyPresentation {
        SafetyPresentation(offline: offline, selfID: { "self" }, api: api)
    }
    @Test func blockListNameOmitsAtAndPreservesWithdrawnCopy() {
        #expect(SafetyPresentation.blockListName(person) == "sample")
        #expect(SafetyPresentation.blockListName(.object(["withdrawn": .bool(true)])) == Copy("txt.common.withdrawn_person").text)
    }
    @Test func foundProfileOnlyForOneResultAndNonemptyQuery() {
        let m = safety()
        m.results = .ready(.object(["people": .array([person])]))
        #expect(m.blockSearchPerson == nil)
        m.query = "sample"
        #expect(m.blockSearchPerson == person)
        m.results = .ready(.object(["people": .array([person, person])]))
        #expect(m.blockSearchPerson == nil)
        m.results = .ready(.object(["people": .array([])]))
        #expect(m.blockSearchPerson == nil)
        m.results = .loading; m.results.failed()
        #expect(m.blockSearchPerson == nil)
    }
    @Test func selfChipDoesNotOpenAndOtherOpens() {
        let m = safety(); m.openPerson(.object(["id": .string("self")])); #expect(m.personID == nil)
        m.openPerson(person); #expect(m.personID == "other")
    }
    @Test func profileNotFoundIsGone() async {
        let m = safety(api: { _, _ in throw APIError("not_found") }); m.openPerson(person); await m.refreshPerson()
        #expect(m.gone); #expect(m.person.stateKey == "st.empty")
    }
    @Test func profileOnlyUsesPersonAndBlockedFlag() async {
        let value: JSONValue = .object(["person": person, "blocked_by_me": .bool(true)])
        let m = safety(api: { op, p in #expect(op == "profile_view"); #expect(p["id"] == .string("other")); return value })
        m.openPerson(person); await m.refreshPerson(); #expect(m.person.value == value)
    }
    @Test func readsKeepPreviousContentOffline() async {
        var fail = true
        let value: JSONValue = .object(["people": .array([person]), "person": person])
        let m = safety(api: { _, _ in if fail { throw ClientFailure.offline }; return value })
        m.openPerson(person); await m.refreshPerson(); await m.refreshBlocks(); await m.search()
        #expect(m.person.stateKey == "st.error"); #expect(m.blocks.stateKey == "st.error"); #expect(m.results.stateKey == "st.error")
        fail = false; await m.refreshPerson(); await m.refreshBlocks(); await m.search()
        fail = true; await m.refreshPerson(); await m.refreshBlocks(); await m.search()
        for load in [m.person, m.blocks, m.results] { #expect(load.stateKey == "st.offline"); #expect(load.value == value) }
    }
    @Test func searchUsesBlockScopeAndServerOrder() async {
        let people: [JSONValue] = [person, .object(["id": .string("second")])]
        let m = safety(api: { op, p in #expect(op == "member_search"); #expect(p["for"] == .string("block")); #expect(p["query"] == .string("sample")); return .object(["people": .array(people)]) })
        m.query = " @sample "; await m.search(); #expect(m.results.value?["people"].list == people)
    }
    @Test func blockAndUnblockNoChangesOnNo() async {
        var calls = 0; let m = safety(api: { _, _ in calls += 1; return .null })
        for blocked in [true, false] { m.askBlock(id: "other", blocked: blocked); m.cancelBlock(); await m.confirmBlock() }
        #expect(calls == 0)
    }
    @Test func blockSuccessRefreshesVisibleContentAndList() async {
        var writes: [[String: JSONValue]] = [], changes = 0
        let m = safety(api: { op, payload in
            if op == "block_set" { writes.append(payload); return .object(["blocked": payload["blocked"]!]) }
            return .object(["people": .array([])])
        }); m.changed = { changes += 1 }
        for blocked in [true, false] { m.askBlock(id: "other", blocked: blocked); await m.confirmBlock() }
        #expect(writes.count == 2); #expect(changes == 2); #expect(m.blocks.value?["people"].list == [])
    }
    @Test func blockNotFoundDisplayed() async {
        let m = safety(api: { _, _ in throw APIError("not_found") }); m.askBlock(id: "other", blocked: true); await m.confirmBlock()
        #expect(m.message?.key == "txt.err.not_found")
    }
    @Test func offlineWritesNeverSendOrRetryAutomatically() async {
        var calls = 0, offline = true
        let m = safety(offline: { offline }, api: { _, _ in calls += 1; return .null })
        m.askBlock(id: "other", blocked: true); await m.confirmBlock(); #expect(m.message?.key == "txt.common.offline_write")
        m.openReport(.avatar(person)); m.reason = "other"; await m.sendReport(); #expect(m.message?.key == "txt.common.offline_write")
        offline = false; await Task.yield(); #expect(calls == 0)
    }
    @Test func reportsCarryImageVersionAndTextSnapshot() {
        let avatar = ReportTarget.avatar(person)!; #expect(avatar.payload["version"] == .number(7)); #expect(avatar.id == "other")
        let icon = ReportTarget.icon(.object(["icon_id": .string("anonymous"), "icon_version": .number(9), "icon_path": .string("image")]))!
        #expect(icon.kind == "street_icon"); #expect(icon.payload["version"] == .number(9)); #expect(icon.id == "anonymous")
        #expect(ReportTarget.icon(.object(["icon_id": .null])) == nil)
        let message = ChatMessage(.object(["created_at": .string("2026-12-04T00:00:00.000Z"), "id": .string("post"), "kind": .string("post"), "body": .string("snapshot"), "mine": .bool(false)]))!
        let target = ReportTarget.message(message)!; #expect(target.body == "snapshot"); #expect(target.payload["version"] == nil)
        let pin = PinRecord(value: .object(["id": .string("pin"), "body": .string("snapshot"), "my_state": .string("none")]))
        #expect(ReportTarget.pin(pin)?.body == "snapshot"); #expect(ReportTarget.pin(pin)?.payload["version"] == nil)
    }
    @Test func hiddenImagesAndOwnTargetsCannotReport() {
        #expect(ReportTarget.avatar(.object(["id": .string("other"), "avatar_path": .null])) == nil)
        #expect(ReportTarget.pin(PinRecord(value: .object(["my_state": .string("host")]))) == nil)
        #expect(ReportTarget.message(ChatMessage(.object(["id": .string("arrival"), "created_at": .string("2026-12-04T00:00:00.000Z"), "kind": .string("arrival")]))!) == nil)
    }
    @Test func descriptionBoundaryUsesUnicodeScalars() {
        #expect(ReportRules.valid("")); #expect(ReportRules.valid(String(repeating: "a", count: ReportRules.descriptionMaximum)))
        #expect(!ReportRules.valid(String(repeating: "a", count: ReportRules.descriptionMaximum + 1)))
        #expect(ReportRules.valid("a\n\tb")); #expect(!ReportRules.valid("a\u{0000}b"))
        #expect(!ReportRules.valid(String(repeating: "a\u{0301}", count: ReportRules.descriptionMaximum)))
    }
    @Test func reportRequiresReasonAndPreservesRetryPayload() async {
        var payloads: [[String: JSONValue]] = []
        let m = safety(api: { _, p in payloads.append(p); if payloads.count == 1 { throw ClientFailure.offline }; return .object(["id": .string("same")]) })
        m.openReport(.avatar(person)); await m.sendReport(); #expect(payloads.isEmpty)
        m.reason = "spam"; await m.sendReport(); #expect(m.reportState == "failed")
        await m.sendReport(); #expect(m.reportState == "sent"); #expect(payloads.count == 2); #expect(payloads[0] == payloads[1]); #expect(!m.canSend)
    }
    @Test(arguments: ["rate_limited", "not_found", "invalid_input", "request_failed"])
    func reportErrors(_ word: String) async {
        let m = safety(api: { _, _ in throw APIError(word) }); m.openReport(.avatar(person)); m.reason = "harassment"; await m.sendReport()
        #expect(m.reportState == (word == "rate_limited" ? "rate_limited" : "failed"))
        #expect(m.message?.key == (word == "rate_limited" ? "txt.common.rate_limited" : word == "not_found" ? "txt.err.not_found" : word == "invalid_input" ? "txt.common.failed" : "txt.report.failed"))
        #expect(m.reason == "harassment")
    }
}

@MainActor struct P34bAccountTests {
    func user(_ email: String, pending: String = "") -> JSONValue { .object(["email": .string(email), "new_email": .string(pending)]) }
    @Test func twoCodesInOrderAndOnlyThenEmailChanges() async {
        var stage = 0, current = "old", calls: [String] = []
        let m = AccountPresentation(offline: { false }, fetch: { self.user(current, pending: stage > 0 && stage < 3 ? "new" : "") }, change: { _ in stage = 1; calls.append("change") }, verify: { email, _ in
            calls.append(email); stage += 1; if stage == 3 { current = "new" }
        })
        await m.refresh(); m.begin(); m.newEmail = "new"; await m.submit(); #expect(m.result == "sent"); #expect(m.step == .currentCode)
        m.code = String(repeating: "0", count: AuthRules.codeDigits); await m.submit(); #expect(m.result == "one_left"); #expect(m.email == "old")
        m.cancel(); await m.refresh(); #expect(m.pending); m.resume(); #expect(m.step == .newCode)
        m.code = String(repeating: "0", count: AuthRules.codeDigits); await m.submit(); #expect(m.result == "done"); #expect(m.email == "new"); #expect(calls == ["change", "old", "new"])
    }
    @Test func unknownPendingRestartsOnlyOnExplicitNext() async {
        var calls = 0
        let m = AccountPresentation(offline: { false }, fetch: { self.user("old", pending: "new") }, change: { _ in calls += 1 }, verify: { _, _ in calls += 1 })
        await m.refresh(); #expect(m.pending); m.resume(); #expect(m.step == .email); #expect(m.newEmail == "new"); #expect(calls == 0)
        await m.submit(); #expect(calls == 1); #expect(m.step == .currentCode)
    }
    @Test func cancelClosesWithoutRequestOrEmailChange() async {
        var calls = 0
        let m = AccountPresentation(offline: { false }, fetch: { self.user("old", pending: "new") }, change: { _ in calls += 1 }, verify: { _, _ in calls += 1 })
        await m.refresh(); m.resume(); m.cancel(); #expect(!m.changing && !m.pending); #expect(calls == 0); #expect(m.email == "old")
    }
    @Test func offlineAccountNeverSendsOrAutomaticallyRetries() async {
        var offline = true, calls = 0
        let m = AccountPresentation(offline: { offline }, fetch: { self.user("old") }, change: { _ in calls += 1 }, verify: { _, _ in calls += 1 })
        await m.refresh(); m.begin(); m.newEmail = "new"; await m.submit(); #expect(m.message?.key == "txt.common.offline_write")
        offline = false; await Task.yield(); #expect(calls == 0)
    }
    @Test func accountReadRetainsOldEmail() async {
        var fail = true
        let m = AccountPresentation(offline: { false }, fetch: { if fail { throw ClientFailure.offline }; return self.user("old") }, change: { _ in }, verify: { _, _ in })
        await m.refresh(); #expect(m.user.stateKey == "st.error"); fail = false; await m.refresh(); fail = true; await m.refresh(); #expect(m.user.stateKey == "st.offline"); #expect(m.email == "old")
    }
    @Test(arguments: ["otp_expired", "over_request_rate_limit", "email_address_invalid"])
    func authErrorCopies(_ word: String) async {
        let m = AccountPresentation(offline: { false }, fetch: { self.user("old") }, change: { _ in throw APIError(word) }, verify: { _, _ in })
        await m.refresh(); m.begin(); m.newEmail = "new"; await m.submit()
        #expect(m.result == "failed"); #expect(m.newEmail == "new"); #expect(m.message == AuthFailure.copy(APIError(word), operation: .send))
    }
    @Test func logoutSharesSettingsAndNoCancels() async {
        var calls = 0
        let settings = SettingsPresentation(offline: { false }, api: { _, _ in .null }, submit: { _ in .null }, upload: { _, _ in }, logout: { calls += 1 })
        settings.confirmingLogout = true; settings.cancelLogout(); await settings.confirmLogout(); #expect(calls == 0)
        settings.confirmingLogout = true; await settings.confirmLogout(); #expect(calls == 1)
    }
}

struct P34bIntegrationTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["P34B_URL"] != nil)) @MainActor
    func realAuthTwoCodesAndOriginalSession() async throws {
        let env = ProcessInfo.processInfo.environment
        let transport = HTTPTransport(configuration: BackendConfiguration(url: URL(string: env["P34B_URL"]!)!, publicKey: env["P34B_KEY"]!))
        let auth = try AuthSession(transport: transport, store: TestCredentials())
        try await auth.login(email: env["P34B_OLD"]!, code: env["P34B_CODE"]!)
        let initial = await auth.current()
        let m = AccountPresentation(offline: { false }, fetch: { try await auth.user() }, change: { try await auth.changeEmail($0) }, verify: { try await auth.verifyEmailChange(email: $0, code: $1) })
        await m.refresh(); m.begin(); m.newEmail = env["P34B_NEW"]!; await m.submit()
        #expect(m.step == .currentCode)
        func code(for address: String) async throws -> String {
            let session = URLSession(configuration: HTTPTransport.sessionConfiguration())
            defer { session.invalidateAndCancel() }
            for _ in 0..<20 {
                let (data, _) = try await session.data(from: URL(string: env["P34B_MAIL"]! + "/api/v1/messages")!)
                let list = try JSONDecoder().decode(JSONValue.self, from: data)
                for row in list["messages"].list where row["To"].list.contains(where: { $0["Address"].string == address }) {
                    guard let id = row["ID"].string else { continue }
                    let (detail, _) = try await session.data(from: URL(string: env["P34B_MAIL"]! + "/api/v1/message/" + id)!)
                    let message = try JSONDecoder().decode(JSONValue.self, from: detail)["Text"].string ?? ""
                    if let range = message.range(of: "\\b[0-9]{\(AuthRules.codeDigits)}\\b", options: .regularExpression) { return String(message[range]) }
                }
                try await Task.sleep(for: .milliseconds(100))
            }
            throw ClientFailure.invalidResponse
        }
        m.code = try await code(for: env["P34B_OLD"]!); await m.submit(); #expect(m.step == .newCode)
        let unchanged = m.email == env["P34B_OLD"]!; #expect(unchanged)
        m.cancel(); await m.refresh(); #expect(m.pending); m.resume(); #expect(m.step == .newCode)
        m.code = try await code(for: env["P34B_NEW"]!); await m.submit(); #expect(m.result == "done")
        let changed = m.email == env["P34B_NEW"]!; #expect(changed)
        let sameSession = await auth.current()?.sessionID == initial?.sessionID; #expect(sameSession)
        try await auth.serverLogout(); try await auth.clear()
    }
}

extension P19CoreTests {
    @Test func emailChangeKeepsExistingSessionWhenAuthIssuesAnother() async throws {
        let original = credential()
        let claims = try JSONEncoder().encode(JSONValue.object(["session_id": .id(UUID())])).base64EncodedString()
        let jwt = ["e30", claims, "signature"].joined(separator: ".")
        let t = transport { _ in (200, .object(["access_token": .string(jwt), "refresh_token": .string(""), "expires_at": .number(10_000), "user": .object(["id": .id(original.user)])])) }
        let auth = try AuthSession(transport: t, store: TestCredentials(), now: { Date(timeIntervalSince1970: 0) })
        try await auth.install(original)
        let generation = await auth.identityGeneration()
        try await auth.verifyEmailChange(email: "", code: "")
        let unchanged = await auth.current() == original; #expect(unchanged)
        #expect(await auth.identityGeneration() == generation)
    }
    @Test func accountUserReadIsAuthenticatedGETWithoutBody() async throws {
        let t = transport { request in
            #expect(request.httpMethod == "GET"); #expect(request.url?.path == "/auth/v1/user")
            #expect(request.httpBody == nil && request.httpBodyStream == nil)
            #expect(request.value(forHTTPHeaderField: "Authorization") != nil)
            return (200, .object(["email": .string("old"), "new_email": .string("new")]))
        }
        let auth = try AuthSession(transport: t, store: TestCredentials(), now: { Date(timeIntervalSince1970: 0) })
        try await auth.install(credential()); let value = try await auth.user()
        #expect(value["new_email"] == .string("new"))
    }
}
