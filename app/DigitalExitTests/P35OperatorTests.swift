import Foundation
import Testing
@testable import DigitalExit

@MainActor struct P35OperatorTests {
    func model(allowed: @escaping () -> Bool = { true }, offline: @escaping () -> Bool = { false }, api: @escaping (String, [String: JSONValue]) async throws -> JSONValue = { _, _ in .null }, submit: @escaping ([String: JSONValue]) async throws -> JSONValue = { _ in .null }, writer: @escaping () -> StickerWriter? = { nil }, locate: @escaping () async -> GeoCoordinate? = { nil }) -> OperatorPresentation {
        OperatorPresentation(allowed: allowed, offline: offline, api: api, submit: submit, writer: writer, locate: locate)
    }
    @Test(arguments: ["op_member_suspend", "op_sticker_replace", "op_sticker_suspend", "op_sticker_delete", "op_area_publish", "op_policy_raise"])
    func alertDismissesBeforeConfirmedTask(_ operation: String) async throws {
        var calls: [(String, [String: JSONValue])] = []
        let m = model(api: { op, payload in calls.append((op, payload)); return .null })
        let payload: [String: JSONValue] = ["id": .string("confirmed-target")]
        m.ask(operation, payload: payload, key: "txt.op.sticker_delete_confirm", action: "txt.op.sticker_delete", destructive: true)
        let presented = try #require(m.confirmation)
        // SwiftUI presenting がボタンに渡す値を捕捉 → Binding.set(false) → Task 実行。
        m.cancelConfirm()
        #expect(m.confirmation == nil)
        await m.confirm(presented)
        #expect(calls.filter { $0.0 == operation }.count == 1)
        #expect(calls.first?.1 == payload)
        if operation == "op_sticker_delete" { #expect(m.screen == .op_stickers) }
    }
    var member: JSONValue { .object(["person": .object(["id": .string("member"), "name": .string("sample")]), "status": .string("active"), "weekly_limit": .number(3), "invite_paused": .bool(false)]) }
    @Test(arguments: ["suspend", "unsuspend", "sticker_replace", "sticker_suspend", "sticker_delete", "area_publish", "policy_raise"])
    func confirmationButtonNamesItsOperation(_ action: String) throws {
        let m = model()
        m.open(.op_member, row: member)
        switch action {
        case "suspend": m.askSuspend()
        case "unsuspend":
            m.selected = .object(["person": member["person"], "status": .string("suspended")])
            m.askSuspend()
        case "sticker_replace": m.askSticker(true)
        case "sticker_suspend": m.askSticker(false)
        case "sticker_delete": m.askStickerDelete()
        case "area_publish":
            m.preview = .object([:]); m.previewIDs = m.selectedIDs; m.askPublish()
        default: m.newVersion = "2"; m.askPolicy()
        }
        let confirmation = try #require(m.confirmation)
        #expect(confirmation.action.text == Copy("txt.op." + action).text)
        #expect(confirmation.action.text != Copy("txt.common.done").text)
        #expect(confirmation.destructive == (action != "unsuspend"))
    }
    @Test func nonOperatorCannotEnterReadWriteOrNFC() async {
        var calls = 0
        let m = model(allowed: { false }, api: { _, _ in calls += 1; return .null }, submit: { _ in calls += 1; return .null }, writer: { calls += 1; return nil })
        for screen in OperatorPresentation.Screen.allCases { m.open(screen); #expect(!m.visible) }
        await m.refresh(); await m.mutate("op_policy_raise", payload: [:]); await m.previewArea(); await m.beginPlace(); await m.write()
        #expect(calls == 0)
    }
    @Test func accessRevokedBeforeConfirmationSendsNothing() async {
        var allowed = true, calls = 0
        let m = model(allowed: { allowed }, api: { _, _ in calls += 1; return .null })
        m.open(.op_member, row: member); m.askSuspend(); allowed = false; await m.confirm(); #expect(calls == 0)
    }
    @Test func mutationsNeverSendReason() async {
        var bodies: [[String: JSONValue]] = []
        let m = model(api: { _, body in bodies.append(body); return .null })
        #expect(m.canSend)
        await m.mutate("op_invite_disable", payload: ["id": .string("invite"), "reason": .string("legacy")])
        #expect(bodies.first?["reason"] == nil)
        #expect(bodies.first?["id"] == .string("invite"))
    }
    @Test(arguments: ["registered", "verified_locked", "installed", "published", "suspended", "replaced"])
    func stickerOnlyShowsAvailableActions(_ state: String) {
        let m = model(); m.selected = .object(["state": .string(state)])
        let expected: [String: Set<String>] = [
            "registered": ["write", "move", "replace", "suspend"],
            "verified_locked": ["installed", "move", "replace", "suspend"],
            "installed": ["move", "replace", "suspend"], "published": ["move", "replace", "suspend"],
            "suspended": ["replace"], "replaced": []]
        #expect(m.stickerActions == expected[state])
    }
    @Test(arguments: ["message", "pin", "avatar", "street_icon"])
    func reportOnlyShowsMatchingActions(_ kind: String) {
        let m = model(); m.selected = .object(["state": .string("open"), "target_kind": .string(kind)])
        let action = kind == "message" ? "delete_message" : kind == "pin" ? "delete_pin" : "hide_image"
        #expect(m.reportActions == Set([action, "resolve_handled", "resolve_no_action"]))
        m.selected = .object(["state": .string("closed"), "target_kind": .string(kind)])
        #expect(m.reportActions.isEmpty)
    }
    @Test func ownAccountCannotBeSuspended() {
        let m = model(); m.open(.op_member, row: member); m.selfID = "member"
        #expect(!m.canSuspendMember); m.askSuspend(); #expect(m.confirmation == nil)
    }
    @Test func areaNeedsEnoughNonCollinearSelectableStickers() {
        let m = model(); let vertices = PinFixture().street["area"].list
        m.rows = vertices.enumerated().map { index, point in
            .object(["id": .string(String(index)), "state": .string("installed"), "place": point])
        }
        m.selectedIDs = Set((0..<OperatorRules.areaMinimum).map(String.init)); #expect(m.canPreviewArea)
        m.selectedIDs.remove("0"); #expect(!m.canPreviewArea)
        m.selectedIDs.insert("0")
        m.rows = m.rows.map { row in .object(["id": row["id"], "state": .string("installed"), "place": vertices[0]]) }
        #expect(!m.canPreviewArea)
    }
    @Test func operatorCopyNeverFallsBackToItemKeys() {
        let m = model()
        for screen in OperatorPresentation.Screen.allCases {
            m.open(screen); #expect(!m.title.text.hasPrefix("txt.")); #expect(!m.title.text.hasPrefix("op_"))
        }
        for state in ["registered", "verified_locked", "installed", "published", "suspended", "replaced", "unknown"] {
            let text = OperatorPresentation.stickerCopy(state).text
            #expect(!text.hasPrefix("txt.")); #expect(!text.hasPrefix("op_"))
        }
    }
    @Test(arguments: ["op_member_suspend", "op_member_restrict", "op_invite_policy", "op_invite_disable", "op_report_resolve", "op_message_delete", "op_pin_delete", "op_image_hide", "op_filter_words_set", "op_policy_raise", "op_sticker_step", "op_sticker_move", "op_sticker_replace", "op_sticker_suspend", "op_sticker_delete", "op_area_publish", "sticker_create"])
    func allWritesOfflineNeverAutoRetry(_ operation: String) async {
        var calls = 0, offline = true
        let m = model(offline: { offline }, api: { _, _ in calls += 1; return .null }, submit: { _ in calls += 1; return .null })
        await m.mutate(operation, payload: [:]); #expect(m.message?.key == "txt.common.offline_write")
        offline = false; await Task.yield(); #expect(calls == 0)
    }
    @Test(arguments: ["suspend", "unsuspend", "replace", "sticker_suspend", "delete", "publish", "policy"])
    func everyConfirmationCancelHasNoEffect(_ action: String) async {
        var calls = 0; let m = model(api: { _, _ in calls += 1; return .null })
        m.open(.op_member, row: member)
        switch action {
        case "suspend": m.askSuspend()
        case "unsuspend": m.selected = .object(["status": .string("suspended"), "person": member["person"]]); m.askSuspend()
        case "replace": m.askSticker(true)
        case "sticker_suspend": m.askSticker(false)
        case "delete": m.askStickerDelete()
        case "publish": m.preview = .object([:]); m.previewIDs = m.selectedIDs; m.askPublish()
        default: m.newVersion = "next"; m.askPolicy()
        }
        #expect(m.confirmation != nil); m.cancelConfirm(); await m.confirm(); #expect(calls == 0)
    }
    @Test(arguments: [true, false]) func suspensionPayloadAndAnswer(_ suspended: Bool) async {
        var sent: [String: JSONValue] = [:]
        let m = model(api: { op, body in if op == "op_member_suspend" { sent = body; return .object(["updated": .bool(true)]) }; return .object(["members": .array([member])]) })
        m.open(.op_member, row: .object(["person": member["person"], "status": .string(suspended ? "active" : "suspended")]))
        m.askSuspend(); #expect(m.confirmation?.destructive == suspended)
        await m.confirm(); #expect(sent == ["id": .string("member"), "suspended": .bool(suspended)]); #expect(m.message?.key == "txt.common.saved")
    }
    @Test(arguments: [true, false]) func restrictionMinuteAndRelease(_ clear: Bool) async {
        var sent: [String: JSONValue] = [:]
        let m = model(api: { op, body in if op == "op_member_restrict" { sent = body }; return .object(["members": .array([member])]) })
        m.open(.op_member, row: member); m.clearRestriction = clear
        m.until = Date(timeIntervalSince1970: 60 * 30 + 42); await m.restrict()
        #expect(sent["id"] == member["person"]["id"]); #expect(sent["reason"] == nil)
        if clear { #expect(sent["until"] == .null) } else { #expect(abs((ServerClock.date(sent["until"]!)?.timeIntervalSince1970 ?? -1) - Double(60 * 30)) < 0.001) }
    }
    @Test func inviteLimitPauseAndDisable() async {
        var sent: [(String, [String: JSONValue])] = []
        let m = model(api: { op, body in sent.append((op, body)); return .object(["members": .array([member]), "invites": .array([])]) })
        m.open(.op_member, row: member); m.weeklyLimit = OperatorRules.inviteMaximum; m.paused = true; await m.invitePolicy()
        #expect(sent[0].1["weekly_limit"] == .number(Double(OperatorRules.inviteMaximum))); #expect(sent[0].1["paused"] == .bool(true))
        m.open(.op_invites); await m.mutate("op_invite_disable", payload: ["id": .string("invite")]); #expect(sent.contains { $0.0 == "op_invite_disable" && $0.1["id"] == .string("invite") && $0.1["reason"] == nil })
    }
    @Test(arguments: ["handled", "no_action"]) func reportResolution(_ resolution: String) async {
        var sent: [String: JSONValue] = [:]
        let row = JSONValue.object(["id": .string("report"), "state": .string("closed")])
        let m = model(api: { op, body in if op == "op_report_resolve" { sent = body }; return row })
        m.open(.op_report, row: row); await m.report("op_report_resolve", resolution: resolution)
        #expect(sent == ["id": .string("report"), "resolution": .string(resolution)]); #expect(m.selected["state"] == .string("closed"))
    }
    @Test(arguments: ["op_message_delete", "op_pin_delete", "op_image_hide"]) func reportActionUsesReportID(_ operation: String) async {
        var sent: [String: JSONValue] = [:]; let m = model(api: { op, body in if op == operation { sent = body }; return .null })
        m.open(.op_report, row: .object(["id": .string("report")])); await m.report(operation)
        #expect(sent == ["report_id": .string("report")])
    }
    @Test(arguments: ["invalid_input", "not_found", "operator_required", "content_blocked"])
    func errorsDoNotShowSuccess(_ word: String) async {
        let m = model(api: { _, _ in throw APIError(word) }); m.newVersion = "next"
        await m.mutate("op_policy_raise", payload: ["version": .string("next")])
        #expect(m.message?.key == (word == "not_found" ? "txt.err.not_found" : word == "content_blocked" ? "txt.err.content_blocked" : "txt.common.failed")); #expect(m.newVersion == "next")
    }
    @Test func reportsBeyondOnePageUseLastCursor() async {
        var cursors: [JSONValue?] = []
        let m = model(api: { op, body in
            #expect(op == "op_reports"); #expect(body["reason"] == nil); #expect(body["state"] == .string("closed")); cursors.append(body["after"])
            let more = body["after"] == nil
            return .object(["reports": .array((0..<(more ? OperatorRules.pageSize : 1)).map { .object(["id": .string(String($0)), "created_at": .string("2026-12-01T00:00:00Z")]) }), "has_more": .bool(more)])
        })
        m.open(.op_reports); m.reportState = "closed"; await m.refresh(); await m.refresh(more: true)
        #expect(m.rows.count == OperatorRules.pageSize + 1); #expect(!m.hasMore)
        #expect(cursors[1] == .object(["id": .string(String(OperatorRules.pageSize - 1)), "created_at": .string("2026-12-01T00:00:00Z")]))
    }
    @Test(arguments: [OperatorPresentation.Screen.op_members, .op_reports, .op_invites, .op_stickers, .op_filter, .op_policy, .op_report, .op_sticker])
    func readStatesRetainPreviousContent(_ screen: OperatorPresentation.Screen) async {
        var fail = true
        let row = JSONValue.object(["id": .string("item"), "state": .string("registered")])
        let value = JSONValue.object(["members": .array([row]), "reports": .array([row]), "invites": .array([row]), "stickers": .array([row]), "words": .array([.string("sample")]), "version": .string("v")])
        let m = model(api: { _, _ in if fail { throw ClientFailure.offline }; return value })
        m.open(screen, row: row); #expect(m.load.stateKey == "st.loading"); await m.refresh(); #expect(m.load.stateKey == "st.error")
        fail = false; await m.refresh(); #expect(m.load.stateKey == "st.ready")
        fail = true; await m.refresh(); #expect(m.load.stateKey == "st.offline"); #expect(m.load.value == value)
    }
    @Test(arguments: [OperatorPresentation.Screen.op_members, .op_reports, .op_invites, .op_stickers, .op_filter])
    func emptyAndOfflineEmpty(_ screen: OperatorPresentation.Screen) async {
        var fail = false; let m = model(api: { _, _ in if fail { throw ClientFailure.offline }; return .object([:]) })
        m.open(screen); await m.refresh(); #expect(m.load.stateKey == "st.empty"); fail = true; await m.refresh(); #expect(m.load.stateKey == "st.offline")
    }
    @Test func filterDraftDiffAndFailureRetention() async {
        var sent: [String: JSONValue] = [:], fail = true
        let m = model(api: { op, body in
            if op == "op_filter_words_set" { sent = body; if fail { throw ClientFailure.offline } }
            return .object(["words": .array([.string("new")])])
        })
        m.open(.op_filter); m.originalWords = ["old", "keep"]; m.words = ["keep"]; m.word = "new"
        await m.saveWords(); #expect(sent["add"] == .array([.string("new")])); #expect(sent["remove"] == .array([.string("old")])); #expect(m.words == ["keep", "new"])
        fail = false; await m.saveWords(); #expect(m.words == ["new"])
    }
    @Test func areaSelectionAndPreviewAreReadOnly() async {
        var calls: [(String, [String: JSONValue])] = []
        let m = model(api: { op, body in calls.append((op, body)); return .object(["area": .array([])]) })
        for state in ["registered", "verified_locked", "installed", "published", "suspended", "replaced"] { m.select(.object(["id": .string(state), "state": .string(state)]), enabled: true) }
        #expect(m.selectedIDs == ["installed", "published"]); await m.previewArea()
        #expect(calls.count == 1); #expect(calls[0].0 == "op_area_preview"); #expect(calls[0].1["reason"] == nil)
        m.askPublish(); #expect(m.confirmation?.payload["ids"] == calls[0].1["ids"])
        m.select(.object(["id": .string("installed"), "state": .string("installed")]), enabled: false); #expect(m.preview == nil)
    }
    @Test func invalidAreaDoesNotPublishOrChangeCurrentArea() async {
        var published = false
        let m = model(api: { op, _ in if op == "op_area_publish" { published = true }; throw APIError("invalid_input") })
        await m.previewArea(); m.askPublish(); await m.confirm(); #expect(!published); #expect(m.message?.key == "txt.common.failed")
    }
    @Test(arguments: [false, true]) func screenCallsStickerWriterAndMismatchNeverLocks(_ mismatch: Bool) async throws {
        let fixture = P26StickerTests(); let row = fixture.row(), store = try fixture.store(), tag = FakeStickerTag(), api = StickerAPI(row)
        defer { try? FileManager.default.removeItem(at: store.file.deletingLastPathComponent()) }
        tag.mismatch = mismatch; let writer = StickerWriter(api: api, store: store, nfc: tag)
        let m = model(api: { _, _ in .object(["stickers": .array([row])]) }, writer: { writer }); m.open(.op_sticker, row: row); await m.write()
        #expect(tag.events == (mismatch ? ["status", "write", "read"] : ["status", "write", "read", "lock"]))
        #expect(m.message?.key == (mismatch ? "txt.op.write_mismatch" : "txt.op.write_done"))
    }
    @Test func screenRecoversLockedTagAfterFailedReport() async throws {
        let fixture = P26StickerTests(); let row = fixture.row(), store = try fixture.store(), tag = FakeStickerTag(), api = StickerAPI(row)
        defer { try? FileManager.default.removeItem(at: store.file.deletingLastPathComponent()) }
        let writer = StickerWriter(api: api, store: store, nfc: tag)
        let m = model(api: { _, _ in .object(["stickers": .array([row])]) }, writer: { writer }); m.open(.op_sticker, row: row)
        await api.fail(true); await m.write(); #expect(try await store.read().stickerID != nil)
        await api.fail(false); tag.events = []; await m.write(); #expect(tag.events == ["status", "read"]); #expect(try await store.read().stickerID == nil)
    }
    @Test func offlineNFCNeverStarts() async {
        var calls = 0; let m = model(offline: { true }, writer: { calls += 1; return nil }); m.selected = .object(["state": .string("registered")]); await m.write(); #expect(calls == 0); #expect(m.message?.key == "txt.common.offline_write")
    }
    @Test func stickerCreateRetryUsesTheSameReceipt() async throws {
        let f = PinFixture(); let api = FakeStreet(time: f.time); let connection = ConnectionState(); let clock = ServerClock(source: f.time.source)
        let store = try IntentStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), endpoint: URL(string: "https://example.invalid")!, sessionID: UUID())
        defer { try? FileManager.default.removeItem(at: store.file.deletingLastPathComponent()) }
        try await clock.synchronize(using: api, connection: connection)
        let commands = CommandClient(api: api, intent: store, connection: connection, clock: clock)
        let m = model(submit: { try await commands.submit(kind: .stickerCreate, body: $0) })
        m.open(.op_sticker_new); m.name = "sample"; m.place = f.center
        await api.settings(fail: true); await m.savePlace(); await m.savePlace()
        let sent = await api.calls.filter { $0.0 == "command_execute" }
        #expect(sent.count == 2); #expect(sent[0].1["id"] == sent[1].1["id"])
        #expect(sent[0].1["body"]?["name"] == .string("sample")); if case .object(let body) = sent[0].1["body"] { #expect(body["reason"] == nil) } else { Issue.record("missing body") }
    }
    @Test func placeUsesAreaMeanAllowsOutsideAndBackDiscards() async {
        let fixture = PinFixture(); var calls: [String] = []
        let m = model(api: { op, _ in calls.append(op); return fixture.street })
        m.open(.op_sticker_new); await m.beginPlace(); #expect(m.placeCenter == fixture.center)
        let vertex = fixture.street["area"].list.first!.coordinate!
        let outside = GeoCoordinate(latitude: fixture.center.latitude + (vertex.latitude - fixture.center.latitude) * 3, longitude: fixture.center.longitude + (vertex.longitude - fixture.center.longitude) * 3)
        m.candidate = outside; m.finishPlace(save: true); #expect(m.place == outside); #expect(m.screen == .op_sticker_new)
        await m.beginPlace(); m.candidate = fixture.center; m.finishPlace(save: false); #expect(m.place == outside); #expect(calls.allSatisfy { $0 == "street_get" })
    }
    @Test func placeWithoutAreaUsesCurrentLocation() async {
        let center = PinFixture().center
        let m = model(api: { _, _ in .object(["area": .null]) }, locate: { center })
        m.open(.op_sticker); await m.beginPlace(); #expect(m.placeCenter == center); #expect(m.candidate == nil)
        m.candidate = center; m.finishPlace(save: true); #expect(m.screen == .op_sticker)
    }
    @Test func placeFailureRetainsMapAndRetryRecovers() async {
        var fail = true; let street = PinFixture().street
        let m = model(api: { _, _ in if fail { throw ClientFailure.offline }; return street })
        m.open(.op_sticker_new); await m.beginPlace()
        #expect(m.load.stateKey == "st.error"); #expect(m.message?.key == "txt.common.failed")
        fail = false; await m.loadPlace(); #expect(m.load.stateKey == "st.ready")
        fail = true; await m.loadPlace()
        #expect(m.load.stateKey == "st.offline"); #expect(m.street == street); #expect(m.message?.key == "txt.common.offline_read")
    }
    @Test(arguments: ["op_sticker_step", "op_sticker_move", "op_sticker_replace", "op_sticker_suspend", "op_area_publish"])
    func stickerOperationsOmitReasonAndRetainAreaUntilPublish(_ operation: String) async {
        let f = PinFixture(); let row = P26StickerTests().row(); var sent: [String: JSONValue] = [:]
        let m = model(api: { op, body in
            if op == operation { sent = body; return row }
            return .object(["stickers": .array([row])])
        })
        m.open(.op_sticker, row: row); m.street = f.street
        let payload: [String: JSONValue] = operation == "op_sticker_step" ? ["id": row["id"], "step": .string("installed")] : operation == "op_area_publish" ? ["ids": .array([row["id"]])] : ["id": row["id"]]
        await m.mutate(operation, payload: payload)
        #expect(sent["reason"] == nil); for (key, value) in payload { #expect(sent[key] == value) }
        if operation != "op_area_publish" { #expect(m.street == f.street) }
    }
    @Test func policyConfirmationSnapshotsVersionWithoutReason() async {
        var sent: [String: JSONValue] = [:]
        let m = model(api: { _, body in sent = body; return .object(["version": body["version"]!]) })
        m.open(.op_policy); m.newVersion = "next"; m.askPolicy(); await m.confirm()
        #expect(sent == ["version": .string("next")]); #expect(m.load.value?["version"] == .string("next"))
    }

    @Test(arguments: ["registered", "verified_locked", "installed", "published", "suspended", "replaced"])
    func deleteStickerReturnsToRefreshedList(_ state: String) async {
        let row = JSONValue.object(["id": .string("remove"), "state": .string(state)])
        let remaining = JSONValue.object(["id": .string("keep"), "state": .string("installed")])
        var deleted = false
        let street = PinFixture().street
        let m = model(api: { op, body in
            if op == "op_sticker_delete" {
                #expect(body == ["id": row["id"]]); deleted = true
                return .object(["deleted": .bool(true)])
            }
            if op == "street_get" { return street }
            #expect(op == "op_stickers")
            return .object(["stickers": .array(deleted ? [remaining] : [row, remaining])])
        })
        m.open(.op_sticker, row: row); m.street = street; m.askStickerDelete()
        #expect(!deleted); #expect(m.confirmation?.destructive == true)
        #expect(m.confirmation?.copy.key == "txt.op.sticker_delete_confirm")
        #expect(Copy("txt.op.sticker_delete").text != "txt.op.sticker_delete")
        await m.confirm()
        #expect(deleted); #expect(m.screen == .op_stickers); #expect(m.selected == .null)
        #expect(m.rows == [remaining]); #expect(m.street == street); #expect(m.confirmation == nil)
    }
    @Test(arguments: ["not_found", "request_failed", "operator_required"])
    func deleteFailureKeepsDetailForRetry(_ word: String) async {
        let row = JSONValue.object(["id": .string("remove"), "state": .string("published")])
        let m = model(api: { _, _ in throw APIError(word) })
        m.open(.op_sticker, row: row); m.askStickerDelete(); await m.confirm()
        #expect(m.screen == .op_sticker); #expect(m.selected == row); #expect(m.message != nil)
        #expect(!m.busy); m.askStickerDelete(); #expect(m.confirmation != nil)
    }

}
