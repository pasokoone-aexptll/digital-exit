import Foundation
import Testing
import SwiftUI
@testable import DigitalExit

@MainActor final class PinFixture {
    let time = TestTime()
    var calls: [(String, [String: JSONValue])] = []
    var writes: [(CommandKind, [String: JSONValue])] = []
    var offline = false
    var restricted: Date?
    var error: Error?
    var result: JSONValue?
    var rows: [PinRecord] = []
    var haptics = 0
    var refreshes = 0
    // 既存の公開範囲の合成見本から中央を計算する。
    var street: JSONValue { .object(["area_version": .number(1), "area": .array([
        GeoCoordinate(latitude: 35.729, longitude: 139.709).json, GeoCoordinate(latitude: 35.729, longitude: 139.713).json,
        GeoCoordinate(latitude: 35.732, longitude: 139.713).json, GeoCoordinate(latitude: 35.732, longitude: 139.709).json]), "stickers": .array([])]) }
    var center: GeoCoordinate { try! StreetArea(response: street).reviewCoordinate }
    lazy var model = PinPresentation(now: time.source.wall(), offline: { self.offline }, restrictedUntil: { self.restricted }, refreshAccount: { self.refreshes += 1 }, feedback: { self.haptics += 1 }, api: { op, payload in
        self.calls.append((op, payload))
        if let error = self.error { throw error }
        switch op {
        case "pin_list": return .object(["pins": .array(self.rows.map(\.value))])
        case "invite_list": return .object(["remaining": .number(10)])
        case "street_get": return self.street
        case "block_set": return .object(["blocked": .bool(true)])
        case "pin_get": return self.result ?? self.pin().value
        default: throw ClientFailure.invalidResponse
        }
    }, submit: { kind, payload in
        self.writes.append((kind, payload))
        if let error = self.error { throw error }
        if kind == .pinDelete { return .object(["deleted": .bool(true)]) }
        let state = ["join": "planned", "arrive": "arrived", "cancel": "none", "leave": "none"][payload["action"]?.string ?? ""] ?? "host"
        return self.result ?? self.pin(state: state).value
    })
    func date(_ seconds: Double) -> JSONValue { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return .string(f.string(from: time.source.wall().addingTimeInterval(seconds))) }
    func pin(_ id: String = "sample", state: String = "none", recruiting: Bool = true, capacity: Int? = PinRules.capacityInitial, arrived: Int = 0, planned: Int = 0, created: Double = 0) -> PinRecord {
        PinRecord(value: .object(["id": .string(id), "version": .number(1), "host": .object(["id": .string("host"), "name": .string("sample")]),
            "body": .string("sample"), "place": center.json, "recruiting": .bool(recruiting), "capacity": capacity.map { .number(Double($0)) } ?? .null,
            "counts": .object(["arrived": .number(Double(arrived)), "planned": .number(Double(planned))]), "arrived": .array([]), "planned": .array([]),
            "my_state": .string(state), "created_at": date(created), "expires_at": date(3600)]))
    }
    func editing() async { await model.beginCreate(); model.draft.body = "sample"; model.draft.place = center }
}

@MainActor struct P32PinTests {
    @Test func numberPillsFitTheirContentWithoutExtraHeight() throws {
        let capacity = ImageRenderer(content: PinNumberPill { Text(verbatim: String(PinRules.capacityInitial)) })
        let duration = ImageRenderer(content: PinNumberPill { CopyText(Copy(PinRules.durationKeys.last!)) })
        let capacitySize = try #require(capacity.uiImage).size
        let durationSize = try #require(duration.uiImage).size
        #expect(durationSize.width >= PinNumberPillStyle.minimumWidth)
        #expect(capacitySize.width >= PinNumberPillStyle.minimumWidth)
        #expect(capacitySize.height == durationSize.height)
        #expect(capacitySize.height == PinNumberPillStyle.height)
    }

    @Test func blankBodyShowsMapToastWithoutSubmittingCreateOrEdit() async {
        for editing in [false, true] {
            for body in ["", " ", "\n\t　"] {
                let f = PinFixture()
                await f.editing()
                if editing { f.model.draft = PinDraft(pin: f.pin(state: "host")) }
                f.model.draft.body = body
                #expect(f.model.draft.bodyIsEmpty)
                let draft = f.model.draft
                await f.model.save()
                #expect(f.writes.isEmpty)
                #expect(f.model.mapNotice?.key == "txt.pin.body_required")
                #expect(f.model.draft == draft)
                #expect(!f.model.working)
            }
        }
    }
    @Test func nonblankBodyIsTrimmedAndSubmitted() async {
        let f = PinFixture(); await f.editing()
        f.model.draft.body = " \n sample　"
        f.model.bodyFocused = true
        f.model.counter = "duration"
        #expect(!f.model.draft.bodyIsEmpty)
        await f.model.save()
        #expect(f.writes.count == 1)
        #expect(f.writes.first?.1["body"] == .string("sample"))
        #expect(!f.model.bodyFocused)
        #expect(f.model.counter == nil)
        #expect(f.model.sheetHeight == .half)
    }
    @Test func countersAreExclusiveAndCanCollapseWithoutForcingHeight() {
        let f = PinFixture()
        #expect(f.model.sheetHeight == .half)
        f.model.selectCounter("duration")
        #expect(f.model.counter == "duration")
        #expect(f.model.sheetHeight == .threeQuarters)
        f.model.selectCounter("capacity")
        #expect(f.model.counter == "capacity")
        f.model.selectCounter(nil)
        #expect(f.model.counter == nil)
        #expect(f.model.sheetHeight == .threeQuarters)
        f.model.sheetHeight = .half
        #expect(!f.model.expanded)
        f.model.sheetHeight = .full
        f.model.selectCounter("duration")
        #expect(f.model.expanded)
    }
    @Test func durationCopiesUseCompactNotation() {
        #expect(PinRules.durationKeys.map { Copy($0).text } == ["15m", "30m", "01h", "03h", "06h", "12h", "24h"])
        #expect(Copy("txt.pin.body_required").text == "ステータスメッセージの入力が必要です")
    }

    @Test func homePartitionsWithoutDuplicatesAndSortsNewest() async {
        let f = PinFixture(); f.rows = [f.pin("a", state: "host"), f.pin("b"), f.pin("c", recruiting: false), f.pin("d", state: "planned"), f.pin("e", state: "arrived"), f.pin("f", created: 5)]
        await f.model.refreshHome()
        #expect(HomeSection.allCases.flatMap { f.model.rows($0) }.count == f.rows.count)
        #expect(f.model.rows(.mine).map(\.id) == ["a"])
        #expect(f.model.rows(.recruiting).map(\.id) == ["f", "b"])
        #expect(f.model.rows(.plain).map(\.id) == ["c"])
        #expect(Set(f.model.rows(.joined).map(\.id)) == ["d", "e"])
    }
    @Test func emptySectionsHaveNoRowsAndEmptyHome() async {
        let f = PinFixture(); await f.model.refreshHome()
        #expect(HomeSection.allCases.allSatisfy { f.model.rows($0).isEmpty }); #expect(f.model.homeLoad.stateKey == "st.empty")
    }
    @Test func homeLoadingErrorRetryAndOfflineRetainRows() async {
        let f = PinFixture(); #expect(f.model.homeLoad.stateKey == "st.loading")
        f.error = ClientFailure.offline; await f.model.refreshHome(); #expect(f.model.homeLoad.stateKey == "st.error")
        #expect(f.model.homeNotice?.key == "txt.common.failed")
        f.error = nil; f.rows = [f.pin()]; await f.model.refreshHome(); #expect(f.model.homeLoad.stateKey == "st.ready")
        f.error = ClientFailure.offline; await f.model.refreshHome(); #expect(f.model.homeLoad.stateKey == "st.offline"); #expect(f.model.pins == f.rows)
        #expect(f.calls.filter { $0.0 == "invite_list" }.count == 1)
    }
    @Test func signalRefreshesOnlyVisibleScreens() async {
        let f = PinFixture(); await f.model.refreshSignal(); #expect(f.calls.isEmpty)
        f.model.homeVisible = true; await f.model.refreshSignal(); #expect(f.calls.map(\.0) == ["pin_list", "invite_list"])
    }
    @Test func openingSelectsLocationAndFetchesDetail() async {
        let f = PinFixture(); await f.model.open(f.pin()); #expect(f.model.surface == .detail); #expect(f.model.focus == f.center)
        #expect(f.calls.first?.0 == "pin_get")
    }
    @Test func joinPresentsJoinedOverDetail() async {
        let f = PinFixture(); await f.model.open(f.pin()); await f.model.attend("join")
        #expect(f.model.joined); #expect(!f.model.joinedUnknown); #expect(f.model.surface == .detail); #expect(f.model.main == .arrive)
        f.model.joined = false; #expect(f.model.surface == .detail)
    }
    @Test func joinedUnknownWhenCurrentStateCannotBeConfirmed() async {
        let f = PinFixture(); await f.model.open(f.pin()); f.result = f.pin().value; await f.model.attend("join")
        #expect(f.model.joinedUnknown)
    }
    @Test func allMainActionsRespectHostRecruitingStateAndCapacity() {
        let f = PinFixture()
        #expect(f.pin(state: "host").main == .edit); #expect(f.pin(recruiting: false).main == .none)
        #expect(f.pin(capacity: 1).main == .full); #expect(f.pin(state: "planned", capacity: 1).main == .arrive)
        #expect(f.pin(state: "arrived").main == .leave); #expect(f.pin(capacity: nil).main == .join)
        #expect(f.pin(capacity: 3, arrived: 1, planned: 1).main == .full)
    }
    @Test(arguments: ["join", "arrive", "cancel", "leave"])
    func attendSendsExactAction(action: String) async {
        let f = PinFixture(); await f.model.open(f.pin()); await f.model.attend(action)
        #expect(f.writes.first?.0 == .pinAttend); #expect(f.writes.first?.1 == ["id": .string("sample"), "action": .string(action)])
        #expect(f.model.selected?.state == ["join": "planned", "arrive": "arrived", "cancel": "none", "leave": "none"][action])
        #expect(f.model.joined == (action == "join"))
    }
    @Test func hostNeverSubmitsAttendance() async { let f = PinFixture(); f.model.selected = f.pin(state: "host"); await f.model.attend("join"); #expect(f.writes.isEmpty) }
    @Test func goneOnNotFoundAndTimeExpiry() async {
        let f = PinFixture(); f.error = APIError("not_found"); await f.model.open(f.pin()); #expect(f.model.notice?.key == "txt.pin.gone")
        f.error = nil; await f.model.open(f.pin()); f.model.tick(f.time.source.wall().addingTimeInterval(3600)); #expect(f.model.errorWord == "not_found"); #expect(f.model.pins.isEmpty)
    }
    @Test(arguments: ["daily_limit", "active_limit", "recruit_limit", "invalid_input", "version_conflict", "content_blocked", "not_recruiting", "full", "posting_restricted"])
    func errorsUseCanonicalCopyAndKeepDraft(word: String) async {
        let f = PinFixture(); await f.editing(); let draft = f.model.draft; f.error = APIError(word); await f.model.save()
        let keys = ["daily_limit":"txt.err.daily_limit", "active_limit":"txt.err.active_limit", "recruit_limit":"txt.err.recruit_limit", "invalid_input":"txt.common.failed", "version_conflict":"txt.err.version_conflict", "content_blocked":"txt.err.content_blocked", "not_recruiting":"txt.err.not_recruiting", "full":"txt.pin.full", "posting_restricted":"txt.common.restricted"]
        #expect(f.model.notice?.key == keys[word]); #expect(f.model.errorWord == word); #expect(f.model.draft == draft)
    }
    @Test func draftDefaultsAndBoundedCounters() {
        let f = PinFixture(); #expect(f.model.draft.payload["duration_min"] == .number(Double(PinRules.durations.last!)))
        #expect(f.model.draft.place == nil); #expect(f.model.draft.body.isEmpty); #expect(!f.model.draft.recruiting)
        f.model.stepDuration(-1); #expect(f.model.draft.durationIndex == 0)
        f.model.stepDuration(100); #expect(f.model.draft.durationIndex == PinRules.durations.count - 1)
        f.model.stepCapacity(-1000); #expect(f.model.draft.capacity == PinRules.capacityMinimum)
        f.model.stepCapacity(1000); #expect(f.model.draft.capacity == PinRules.capacityMaximum)
    }
    @Test func editingSendsAllChangedFieldsTogetherWithoutDuration() async {
        let f = PinFixture(); f.model.selected = f.pin(state: "host"); await f.model.beginEdit()
        f.model.draft.body = "changed"; f.model.draft.capacity = PinRules.capacityMinimum
        await f.model.save(); #expect(f.writes.count == 1); #expect(f.writes[0].0 == .pinEdit)
        #expect(f.writes[0].1["duration_min"] == nil); #expect(f.writes[0].1["body"] == .string("changed")); #expect(f.writes[0].1["capacity"] == .number(1))
        #expect(f.model.surface == .detail)
    }
    @Test func unchangedEditOmitsUnchangedFields() {
        let f = PinFixture(); #expect(PinDraft(pin: f.pin(state: "host")).payload == ["id": .string("sample"), "version": .number(1)])
    }
    @Test func disablingRecruitingOmitsCapacity() {
        let f = PinFixture(); var draft = PinDraft(pin: f.pin(state: "host")); draft.recruiting = false
        #expect(draft.payload["capacity"] == nil); #expect(draft.payload["recruiting"] == .bool(false))
    }
    @Test func placeBackPreservesOriginalDraftAndDoesNotWrite() async {
        let f = PinFixture(); await f.editing(); let before = f.model.draft
        f.model.beginPlace(current: nil); f.model.candidate = nil; f.model.backFromPlace()
        #expect(f.model.draft == before); #expect(f.writes.isEmpty); #expect(f.haptics == 0)
    }
    @Test func placeDonePreservesInputAndGivesSuccessHapticWithoutWrite() async {
        let f = PinFixture(); await f.editing(); f.model.draft.place = nil
        f.model.beginPlace(current: f.center); #expect(f.model.placeCenter == f.center); #expect(!f.model.canPlace)
        f.model.candidate = f.center; f.model.finishPlace(); #expect(f.model.draft.place == f.center); #expect(f.model.draft.body == "sample")
        #expect(f.model.surface == .edit); #expect(f.haptics == 1); #expect(f.writes.isEmpty)
    }
    @Test func outsideCannotFinishAndCreateCentersOnVertexMean() async {
        let f = PinFixture(); await f.editing(); f.model.draft.place = nil
        let area = try! StreetArea(response: f.street)
        let outside = GeoCoordinate(latitude: area.vertices[0].latitude - 1, longitude: area.vertices[0].longitude)
        f.model.beginPlace(current: outside); #expect(f.model.placeCenter == area.reviewCoordinate)
        f.model.candidate = outside; f.model.finishPlace(); #expect(f.model.outside); #expect(!f.model.canPlace); #expect(f.model.surface == .place)
    }
    @Test func closeDiscardsWithoutConfirmation() async { let f = PinFixture(); await f.editing(); f.model.close(); #expect(f.model.draft == PinDraft()); #expect(f.writes.isEmpty) }
    @Test func unpublishedAreaCannotPlaceOrSave() async {
        let f = PinFixture(); await f.editing(); f.model.street = .object(["area": .null]); f.model.beginPlace(current: nil); await f.model.save()
        #expect(f.model.surface == .edit); #expect(f.writes.isEmpty); #expect(f.model.notice?.key == "txt.map.area_unpublished")
    }
    @Test func deleteNoChangesNothingAndYesDeletes() async {
        let f = PinFixture(); f.model.selected = f.pin(state: "host"); await f.model.beginEdit(); let before = f.model.draft
        f.model.deleteVisible = true; f.model.cancelDelete(); #expect(f.model.draft == before); #expect(f.writes.isEmpty)
        f.model.deleteVisible = true; await f.model.confirmDelete(); #expect(f.writes.first?.0 == .pinDelete); #expect(f.model.surface == .none)
    }
    @Test func blockNoChangesNothingAndYesCallsContract() async {
        let f = PinFixture(); await f.model.open(f.pin()); let before = f.model.selected; let count = f.calls.count
        f.model.requestBlock(); f.model.cancelBlock(); #expect(f.model.selected == before); #expect(f.calls.count == count)
        f.model.requestBlock(); await f.model.confirmBlock(); #expect(f.calls.last?.0 == "block_set"); #expect(f.model.surface == .none)
    }
    @Test(arguments: [CommandKind.pinCreate, .pinEdit, .pinDelete, .pinAttend])
    func offlineWriteDoesNotSendOrAutoRetry(kind: CommandKind) async {
        let f = PinFixture(); await f.editing()
        if kind != .pinCreate { f.model.selected = f.pin(state: kind == .pinAttend ? "none" : "host"); if kind != .pinAttend { await f.model.beginEdit() } }
        f.offline = true
        switch kind { case .pinAttend: await f.model.attend("join"); case .pinDelete: await f.model.confirmDelete(); default: await f.model.save() }
        #expect(f.writes.isEmpty); #expect(f.model.notice?.key == "txt.common.offline_write")
        f.offline = false; f.model.tick(f.time.source.wall().addingTimeInterval(1)); #expect(f.writes.isEmpty)
    }
    @Test func restrictionBlocksSaveButAllowsDeleteAndAttendance() async {
        let f = PinFixture(); await f.editing(); f.restricted = f.time.source.wall().addingTimeInterval(100); await f.model.save(); #expect(f.writes.isEmpty)
        f.model.selected = f.pin(); await f.model.attend("join"); #expect(f.writes.count == 1)
        f.model.selected = f.pin(state: "host"); await f.model.beginEdit(); await f.model.confirmDelete(); #expect(f.writes.last?.0 == .pinDelete)
    }
    @Test(arguments: [CommandKind.pinCreate, .pinEdit, .pinDelete, .pinAttend])
    func manualRetryUsesSameReceiptAndExpiredReceiptIsReplaced(kind: CommandKind) async throws {
        let f = PinFixture(); let api = FakeStreet(time: f.time); let connection = ConnectionState(); let clock = ServerClock(source: f.time.source)
        let store = try IntentStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), endpoint: URL(string: "https://example.invalid")!, sessionID: UUID())
        defer { Task { try? await store.erase() } }
        try await clock.synchronize(using: api, connection: connection)
        let commands = CommandClient(api: api, intent: store, connection: connection, clock: clock)
        let model = PinPresentation(now: f.time.source.wall(), api: { _, _ in f.street }, submit: { try await commands.submit(kind: $0, body: $1) })
        await model.beginCreate(); model.draft.body = "sample"; model.draft.place = f.center
        if kind != .pinCreate { model.selected = f.pin(state: kind == .pinAttend ? "none" : "host"); if kind != .pinAttend { await model.beginEdit() } }
        func press() async {
            switch kind { case .pinAttend: await model.attend("join"); case .pinDelete: await model.confirmDelete(); default: await model.save() }
        }
        await api.settings(fail: true); await press(); await press()
        let sent = await api.calls.filter { $0.0 == "command_execute" }
        #expect(sent.count == 2); #expect(sent[0].1["id"] == sent[1].1["id"])
        #expect(await api.calls.filter { $0.0 == "command_prepare" }.count == 1)
        let old = try await store.read().commands[0]
        try await store.save(PendingCommand(id: old.id, kind: old.kind, body: old.body, acceptUntil: Date(timeIntervalSince1970: -1)))
        await api.settings(fail: true, expired: true); await press()
        #expect(await api.calls.filter { $0.0 == "command_prepare" }.count == 2)
        #expect(await api.calls.filter { $0.0 == "command_status" }.count == 1)
        #expect(await api.calls.last?.1["id"] != sent[0].1["id"])
    }
    @Test func countAndRemainingUseLocalizedFormats() {
        #expect(PinText.count(2, 4) == "2/4人"); #expect(PinText.count(2, nil) == "2人")
        #expect(PinText.remaining(4800) == "1時間20分"); #expect(PinText.remaining(61) == "1分"); #expect(PinText.remaining(59) == "1分未満")
    }

    @Test func pushRequestsPermissionOnlyOnFirstHomeOpen() async {
        let device = FakePush(); device.allowed = false
        let push = PushCoordinator(device: device, api: PushAPI())
        push.foreground(homeOpened: false); await P25NotificationTests().settle()
        push.foreground(homeOpened: true); await P25NotificationTests().settle()
        push.foreground(homeOpened: true); await P25NotificationTests().settle()
        #expect(device.requests == [false, true, false]); #expect(device.registrations == 0)
    }
    @Test func homeOpenDuringExistingPermissionCheckIsNotLost() async {
        let device = FakePush(); device.allowed = false
        let push = PushCoordinator(device: device, api: PushAPI())
        push.foreground(homeOpened: false); push.foreground(homeOpened: true)
        await P25NotificationTests().settle(); #expect(device.requests == [false, true])
    }
    @Test func serverCapacityRemovalAndRecruitingOffReplaceRoster() async {
        let f = PinFixture(); f.model.selected = f.pin(state: "host", planned: 5); await f.model.beginEdit()
        f.result = f.pin(state: "host", capacity: 1).value; f.model.draft.capacity = 1; await f.model.save()
        #expect(f.model.selected?.planned.isEmpty == true); #expect(f.model.selected?.capacity == 1)
        f.result = f.pin(state: "host", recruiting: false, capacity: nil).value; await f.model.setRecruiting(false)
        #expect(f.model.selected?.recruiting == false); #expect(f.model.selected?.capacity == nil)
    }
    @Test func createSuccessOpensSavedDetailAndClearsDraft() async {
        let f = PinFixture(); await f.editing(); await f.model.save()
        #expect(f.writes.first?.0 == .pinCreate); #expect(f.model.surface == .detail)
        #expect(f.model.selected?.id == "sample"); #expect(f.model.draft == PinDraft())
        #expect(f.model.focus == f.model.selected?.place)
    }
    @Test func editFailureKeepsAllChangesTogetherWithoutReplacingPin() async {
        let f = PinFixture(); let original = f.pin(state: "host"); f.model.selected = original; await f.model.beginEdit()
        f.model.draft.body = "changed"; f.model.draft.recruiting = false
        f.model.draft.place = try! StreetArea(response: f.street).vertices[0]
        let changed = f.model.draft; f.error = APIError("recruit_limit"); await f.model.save()
        #expect(f.writes.count == 1); #expect(f.writes[0].1 == changed.payload)
        #expect(f.model.selected == original); #expect(f.model.draft == changed); #expect(f.model.surface == .edit)
    }
    @Test func ownPinErrorHidesAttendanceAndRefreshesAccount() async {
        let f = PinFixture(); f.model.selected = f.pin(); f.error = APIError("own_pin"); await f.model.attend("join")
        #expect(f.model.main == .none); #expect(f.refreshes == 1); #expect(!f.model.joined)
    }
    @Test func locationBridgeUsesAcceptedSampleOnly() async throws {
        let tests = P23LocationTests()
        let (observer, _, time, _, _) = try await tests.fixture()
        #expect(observer.latestCoordinate == nil)
        await observer.receive(tests.sample(time, age: 1))
        #expect(observer.latestCoordinate == nil)
        await observer.receive(tests.sample(time))
        #expect(observer.latestCoordinate == tests.inside)
    }
    @Test func detailOfflineUsesReadCopyAndRetainsPin() async {
        let f = PinFixture(); f.error = ClientFailure.offline
        await f.model.open(f.pin())
        #expect(f.model.selected == f.pin()); #expect(f.model.notice?.key == "txt.common.offline_read")
    }
    @Test func publishedBoundaryChangesDoNotHideExistingPin() async {
        let f = PinFixture(); f.rows = [f.pin()]; f.model.street = .object(["area": .null]); await f.model.refreshHome()
        #expect(f.model.rows(.recruiting).count == 1)
    }

    @Test func previewTracksDraftAndPlacementWithoutSaving() async {
        let f = PinFixture(); await f.editing()
        #expect(f.model.previewPlace == f.model.draft.place)
        f.model.draft.recruiting = true; f.model.draft.capacityEnabled = true
        f.model.draft.capacity = PinRules.capacityMinimum
        #expect(f.model.previewCapacity == PinRules.capacityMinimum)
        f.model.draft.recruiting = false
        #expect(f.model.previewCapacity == nil)
        let before = f.model.draft
        f.model.beginPlace(current: nil)
        #expect(f.model.surface == .place)
        #expect(f.model.candidate == before.place)
        f.model.candidate = try! StreetArea(response: f.street).vertices.first
        #expect(f.model.previewPlace == f.model.candidate)
        #expect(f.model.draft == before)
        f.model.backFromPlace()
        #expect(f.model.previewPlace == before.place)
        #expect(f.model.surface == .edit)
        f.model.close()
        #expect(f.model.previewPlace == nil)
        #expect(f.writes.isEmpty)
    }

}
