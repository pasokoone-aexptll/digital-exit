import Foundation
import Testing
import SwiftUI
@testable import DigitalExit

@MainActor struct P33InboxTests {
    func item(_ id: String = "notice", kind: String = "pin_changed", body: JSONValue = .string("sample"), message: JSONValue = .string("message"), date: String = "2026-12-04T00:05:00.000Z") -> JSONValue {
        .object(["id": .string(id), "kind": .string(kind), "pin_id": .string("pin"), "pin_body": body,
                 "message_id": message, "created_at": .string(date), "actor": .object(["name": .string("sample")])])
    }
    func setup(_ rows: [JSONValue], api: @escaping @MainActor (String, [String: JSONValue]) async throws -> JSONValue = { _, _ in .object(["acked": .bool(true)]) }) async -> InboxPresentation {
        let signals = SignalState(); signals.fetchNotifications = { .object(["items": .array(rows)]) }
        let model = InboxPresentation(signals: signals, api: api); await model.refresh(); return model
    }
    @Test func inboxRowUsesRequestedGaps() {
        // 行の間を広く、行の中を狭く（オーナーの指示 2026-12-08）。
        #expect(InboxStyle.rowSpacing == 30)
        #expect(InboxStyle.titleSpacing == 4)
        #expect(InboxStyle.timeSpacing == 6)
    }
    @Test(arguments: ["pin_joined", "pin_changed", "pin_deleted", "pin_ended", "pin_removed", "mention", "report_handled"])
    func everyKindUsesCanonicalCopy(_ kind: String) {
        let row = InboxItem(value: item(kind: kind))
        #expect(row.text.key == "txt.notice." + kind)
        #expect(row.text.text != row.text.key)
        #expect(!row.text.text.contains("{0}"))
    }
    @Test func deletedBodyAndMissingTargets() {
        for kind in ["pin_joined", "pin_changed", "pin_deleted", "pin_ended", "pin_removed"] {
            let row = InboxItem(value: item(kind: kind, body: .null))
            #expect(row.body == Copy("txt.pin.deleted_body").text); #expect(!row.targetAvailable)
        }
        #expect(!InboxItem(value: item(kind: "mention", message: .null)).targetAvailable)
        #expect(!InboxItem(value: item(kind: "report_handled")).targetAvailable)
        #expect(InboxItem(value: item(kind: "mention")).targetAvailable)
    }
    @Test func datesAndRowsNewestFirst() async {
        let model = await setup([item("old", date: "2026-12-01T00:00:00.000Z"), item("early"), item("late", date: "2026-12-04T01:00:00.000Z")])
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let days = model.days(calendar: calendar)
        #expect(days.count == 2); #expect(days[0].items.map(\.id) == ["late", "early"]); #expect(days[1].items[0].id == "old")
        #expect(InboxPresentation.heading(days[0].id, now: days[0].id, calendar: calendar) == Copy("txt.inbox.today").text)
        #expect(InboxPresentation.heading(days[1].id, now: days[0].id, calendar: calendar) == "12/1")
    }
    @Test func readStatesRetainContentAndEmptyAndRecover() async {
        let signals = SignalState(); let model = InboxPresentation(signals: signals, api: { _, _ in .null })
        #expect(model.load.stateKey == "st.loading")
        signals.fetchNotifications = { throw ClientFailure.offline }; await model.refresh(); #expect(model.load.stateKey == "st.error")
        let row = item(); signals.fetchNotifications = { .object(["items": .array([row])]) }; await model.refresh()
        model.open(model.items[0]); #expect(model.load.stateKey == "st.ready")
        signals.fetchNotifications = { throw ClientFailure.offline }; await model.refresh()
        #expect(model.load.stateKey == "st.offline"); #expect(model.items.count == 1); #expect(model.selected != nil)
        signals.fetchNotifications = { .object(["items": .array([])]) }; await model.refresh()
        #expect(model.load.stateKey == "st.empty"); #expect(model.selected == nil); #expect(!MemberTabs.hasNotifications(signals.notifications))
        signals.fetchNotifications = { throw ClientFailure.offline }; await model.refresh(); #expect(model.load.stateKey == "st.offline")
        if case .offlineEmpty(let copy) = model.load { #expect(copy.key == "txt.inbox.empty") } else { Issue.record("empty lost") }
    }
    @Test func serverReplacementAndBlockRemovalReplaceListAndBadge() async {
        let model = await setup([item()]); model.open(model.items[0])
        let changed = item(body: .string("changed")); model.signals.fetchNotifications = { .object(["items": .array([changed])]) }
        await model.refresh(); #expect(model.selected?.body == "changed"); #expect(model.items.count == 1)
        model.signals.fetchNotifications = { .object(["items": .array([])]) }; await model.refresh()
        #expect(model.selected == nil); #expect(!MemberTabs.hasNotifications(model.signals.notifications))
    }
    @Test func backAndOpenDoNotAcknowledge() async {
        var calls = 0
        let model = await setup([item()], api: { _, _ in calls += 1; return .null })
        model.open(model.items[0]); model.back(); #expect(calls == 0); #expect(model.items.count == 1)
    }
    @Test func ackWaitsForSuccessAndDisablesRepeatedWrites() async {
        var continuation: CheckedContinuation<JSONValue, Error>?
        var calls = 0
        let model = await setup([item()], api: { name, payload in
            calls += 1; #expect(name == "notification_ack"); #expect(payload == ["id": .string("notice")])
            return try await withCheckedThrowingContinuation { continuation = $0 }
        })
        model.open(model.items[0]); let task = Task { await model.acknowledge() }
        while continuation == nil { await Task.yield() }
        #expect(model.working); #expect(model.selected != nil); #expect(model.items.count == 1)
        await model.acknowledge(); model.back(); #expect(calls == 1); #expect(model.selected != nil)
        continuation?.resume(returning: .object(["acked": .bool(true)])); await task.value
        #expect(model.selected == nil); #expect(model.items.isEmpty); #expect(!MemberTabs.hasNotifications(model.signals.notifications))
    }
    @Test func offlineWriteDoesNotSendOrAutomaticallyRetry() async {
        let connection = ConnectionState(); connection.offline = true
        var calls = 0; let signals = SignalState(); let row = item()
        signals.fetchNotifications = { .object(["items": .array([row])]) }
        let model = InboxPresentation(signals: signals, offline: { connection.offline }, api: { _, _ in calls += 1; return .object(["acked": .bool(true)]) })
        await model.refresh(); model.open(model.items[0]); await model.acknowledge()
        #expect(calls == 0); #expect(model.notice?.key == "txt.common.offline_write"); #expect(model.selected != nil)
        connection.offline = false; await Task.yield(); #expect(calls == 0)
        await model.acknowledge(); #expect(calls == 1)
    }
    @Test func ackFailureRetainsDetailAndManualRetryUsesSameNotificationID() async {
        var payloads: [[String: JSONValue]] = []
        let model = await setup([item()], api: { _, payload in
            payloads.append(payload)
            if payloads.count == 1 { throw ClientFailure.offline }
            return .object(["acked": .bool(true)])
        })
        model.open(model.items[0]); await model.acknowledge(); #expect(model.selected != nil); #expect(model.items.count == 1)
        await model.acknowledge(); #expect(payloads.count == 2); #expect(payloads[0] == payloads[1]); #expect(model.selected == nil)
    }
    @Test func invalidAckResponseDoesNotRemove() async {
        let model = await setup([item()], api: { _, _ in .object(["acked": .bool(false)]) })
        model.open(model.items[0]); await model.acknowledge(); #expect(model.selected != nil); #expect(model.items.count == 1)
    }
    @Test func mentionOpensMapWithoutReadingPushDataOrAck() async {
        var calls = 0; var maps = 0
        let model = await setup([item(kind: "mention")], api: { _, _ in calls += 1; return .null })
        model.open(model.items[0]); await model.openTarget(pin: { _ in Issue.record("pin") }, chat: { maps += 1 })
        #expect(calls == 0); #expect(maps == 1); #expect(model.items.count == 1)
    }
    @Test func hiddenTargetDoesNotNavigate() async {
        let model = await setup([item(kind: "report_handled")])
        model.open(model.items[0]); await model.openTarget(pin: { _ in Issue.record("pin") }, chat: { Issue.record("chat") })
        #expect(model.selected != nil)
    }
    @Test func pushCardRendersCompactlyAndIgnoresRepeatedEnable() async throws {
        var requests = 0
        let push = InboxPushPresentation(status: { .notDetermined }, request: {
            requests += 1; await Task.yield(); return false
        }, settings: {}, register: {})
        await push.refresh()
        let renderer = ImageRenderer(content: InboxPushCard(push: push).frame(width: 343))
        let image = try #require(renderer.cgImage)
        #expect(image.height < 80)
        let first = Task { await push.enable() }; await Task.yield()
        await push.enable(); await first.value
        #expect(requests == 1); #expect(push.showEnable)
    }
    @Test func pushPermissionRoutesAndRefreshes() async {
        var status: InboxPushPresentation.Permission = .notDetermined
        var requests = 0; var settings = 0; var registrations = 0
        let push = InboxPushPresentation(status: { status }, request: { requests += 1; status = .allowed; return true }, settings: { settings += 1 }, register: { registrations += 1 })
        await push.refresh(); #expect(push.showEnable)
        await push.enable(); #expect(requests == 1); #expect(!push.showEnable); #expect(registrations == 1)
        status = .denied; await push.refresh(); await push.enable(); #expect(settings == 1); #expect(requests == 1)
        status = .allowed; await push.refresh(); #expect(!push.showEnable)
    }
    @Test func pinUsesExistingHomeRouteAndPlace() async {
        let fixture = PinFixture(); let record = fixture.pin("pin")
        var calls = 0
        let model = await setup([item()], api: { name, payload in
            calls += 1; #expect(name == "pin_get"); #expect(payload == ["id": .string("pin")]); return record.value
        })
        model.open(model.items[0]); await model.checkTarget()
        await model.openTarget(pin: { pin in await fixture.model.open(pin) }, chat: { Issue.record("chat") })
        #expect(calls == 2); #expect(fixture.model.surface == .detail)
        #expect(fixture.model.focus == record.place); #expect(model.items.count == 1)
    }
    @Test func invisiblePinHidesOpenAfterServerAnswer() async {
        let model = await setup([item()], api: { _, _ in throw APIError("not_found") })
        model.open(model.items[0]); await model.checkTarget(); await model.openTarget(pin: { _ in Issue.record("pin") }, chat: {})
        #expect(model.selected != nil); #expect(!model.canOpenTarget)
    }
    @Test func ackInvalidatesOlderInFlightList() async {
        let model = await setup([item()]); model.open(model.items[0])
        var pending: CheckedContinuation<JSONValue, Error>?
        model.signals.fetchNotifications = { try await withCheckedThrowingContinuation { pending = $0 } }
        let task = Task { await model.refresh() }
        while pending == nil { await Task.yield() }
        await model.acknowledge()
        pending?.resume(returning: .object(["items": .array([item()])]))
        await task.value; #expect(model.items.isEmpty)
    }
    @Test func tabRefreshReplacesListAndBadgeTogether() async {
        let model = await setup([]); var reads = 0; let row = item()
        model.signals.fetchNotifications = { reads += 1; return .object(["items": .array([row])]) }
        await model.refresh()
        #expect(reads == 1); #expect(model.items.count == 1); #expect(MemberTabs.hasNotifications(model.signals.notifications))
    }

    @Test func expiryBoundaryUpdatesDetailListAndBadgeEvenOffline() async {
        let model = await setup([item()]); model.open(model.items[0]); let created = model.items[0].created
        model.signals.expireNotifications(at: created.addingTimeInterval(DeviceRules.notificationLifetime - 1))
        #expect(model.items.count == 1)
        model.signals.fetchNotifications = { throw ClientFailure.offline }; await model.refresh()
        model.signals.expireNotifications(at: created.addingTimeInterval(DeviceRules.notificationLifetime)); await model.updated()
        #expect(model.items.isEmpty); #expect(model.selected == nil); #expect(!MemberTabs.hasNotifications(model.signals.notifications))
    }

}
