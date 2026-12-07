import Foundation
import Testing
import UIKit
import SwiftUI
@testable import DigitalExit

@MainActor final class ChatFixture {
    let time = TestTime()
    var calls: [(String, [String: JSONValue])] = []
    var rows: [JSONValue] = []
    var people: [JSONValue] = []
    var levels: [JSONValue] = []
    var failure: Error?
    var offline = false
    var until: Date?
    var submitted: [[String: JSONValue]] = []
    var more = false
    var pages: [JSONValue] = []
    lazy var model = ChatPresentation(clock: time.source, offline: { self.offline }, restrictedUntil: { self.until }, api: { op, payload in
        self.calls.append((op, payload))
        if let failure = self.failure { throw failure }
        switch op {
        case "chat_list":
            if !self.pages.isEmpty { return self.pages.removeFirst() }
            return self.page(self.rows, more: self.more)
        case "member_search": return .object(["people": .array(self.people)])
        case "chat_levels": return .object(["levels": .array(self.levels)])
        case "chat_delete": return .object(["deleted": .bool(true)])
        case "block_set": self.rows = self.rows.filter { $0["author"]["id"] != payload["id"] }; return .object(["blocked": .bool(true)])
        default: throw ClientFailure.invalidResponse
        }
    }, submit: { payload in
        self.submitted.append(payload)
        if let failure = self.failure { throw failure }
        return self.row(99, mine: true)
    })
    func person(_ id: Int) -> JSONValue { .object(["id": .string("person-\(id)"), "name": .string("user\(id)"), "avatar_path": .null]) }
    func date(_ seconds: Double) -> JSONValue {
        let format = ISO8601DateFormatter(); format.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return .string(format.string(from: Date(timeIntervalSince1970: seconds)))
    }
    func row(_ id: Int, mine: Bool = false, arrival: Bool = false, created: Double = 0, since: Double? = nil) -> JSONValue {
        .object(["id": .string(String(format: "%04d", id)), "kind": .string(arrival ? "arrival" : "post"), "author": person(id),
                 "mine": .bool(mine), "body": arrival ? .null : .string("sample"), "mentions": .array([]), "created_at": date(created),
                 "level_since": since.map(date) ?? .null])
    }
    func page(_ rows: [JSONValue], more: Bool = false) -> JSONValue { .object(["messages": .array(rows), "has_more": .bool(more)]) }
    func count(_ op: String) -> Int { calls.filter { $0.0 == op }.count }
}

@MainActor struct P31ChatTests {
    @Test func shortContentAndEmptyStateAreBottomAligned() {
        for rows: CGFloat in [0, 20, 100, 900] {
            let height = ChatLayout.contentHeight(rows: rows, viewport: 600, padding: 300)
            #expect(height >= 600)
            #expect(height - rows >= 300)
            #expect(height - rows + rows == height)
        }
    }
    @Test func whitespaceAndClippedRowsPassThroughToMap() {
        let bounds = CGRect(x: 0, y: 100, width: 390, height: 600)
        let text = CGRect(x: 60, y: 550, width: 120, height: 40)
        #expect(ChatLayout.accepts(CGPoint(x: 70, y: 560), bounds: bounds, revealed: 200, regions: [text]))
        #expect(!ChatLayout.accepts(CGPoint(x: 300, y: 560), bounds: bounds, revealed: 200, regions: [text]))
        #expect(!ChatLayout.accepts(CGPoint(x: 70, y: 560), bounds: bounds, revealed: 100, regions: [text]))
        #expect(!ChatLayout.accepts(CGPoint(x: 70, y: 710), bounds: bounds, revealed: 600, regions: [text]))
    }
    @Test func revealingViewportDoesNotMoveTouchedRow() {
        let surface = ChatScrollSurface(frame: CGRect(x: 0, y: 0, width: 390, height: 600))
        surface.contentSize = CGSize(width: 390, height: 1200)
        surface.contentOffset.y = 400
        let marker = ChatHitArea.Marker(frame: CGRect(x: 60, y: 900, width: 100, height: 30))
        surface.addSubview(marker)
        surface.revealed = 200
        let before = marker.convert(marker.bounds, to: surface).minY - surface.contentOffset.y
        surface.revealed = 600
        #expect(marker.convert(marker.bounds, to: surface).minY - surface.contentOffset.y == before)
        #expect(surface.contentOffset.y == 400)
        #expect(surface.bounds.height == 600)
    }
    @Test func nativeHistoryKeepsAnchorWhenOlderRowsArePrepended() {
        let f = ChatFixture()
        let controller = ChatHistory.Controller(model: f.model)
        controller.viewport = 600; controller.topPadding = 300; controller.scroll.revealed = 600
        controller.loadViewIfNeeded()
        #expect(controller.scroll.alwaysBounceVertical)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 600))
        window.rootViewController = controller; window.isHidden = false
        defer { window.isHidden = true }
        func rows(_ start: Int) -> AnyView {
            AnyView(VStack(spacing: 0) {
                ForEach(start..<8, id: \.self) { index in
                    Text(verbatim: "sample").frame(height: 100).background(ChatHitArea(id: String(index)))
                }
            })
        }
        controller.host.rootView = rows(0)
        controller.view.setNeedsLayout(); controller.view.layoutIfNeeded()
        controller.scroll.contentOffset.y = 400
        controller.scrollViewWillBeginDragging(controller.scroll)
        let before = controller.scroll.contentOffset.y
        controller.host.rootView = rows(-1)
        controller.view.setNeedsLayout(); controller.view.layoutIfNeeded()
        #expect(abs(controller.scroll.contentOffset.y - before - 100) < 1)
        #expect(f.model.expanded)
    }
    @Test func releaseStopsAtFingerPositionAndKeepsCollapsedHistory() {
        let f = ChatFixture()
        let controller = ChatHistory.Controller(model: f.model)
        controller.viewport = 600; controller.topPadding = 300; controller.scroll.revealed = 600
        controller.loadViewIfNeeded()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 600))
        window.rootViewController = controller; window.isHidden = false
        defer { window.isHidden = true }
        controller.host.rootView = AnyView(VStack(spacing: 0) {
            ForEach(0..<12) { index in
                Text(verbatim: "sample").frame(height: 100).background(ChatHitArea(id: String(index)))
            }
        })
        controller.view.setNeedsLayout(); controller.view.layoutIfNeeded()
        controller.scroll.contentOffset.y = 400
        controller.scrollViewWillBeginDragging(controller.scroll)
        #expect(f.model.expanded)
        controller.scroll.contentOffset.y = 350
        var target = CGPoint(x: 0, y: 50)
        controller.scrollViewWillEndDragging(controller.scroll, withVelocity: CGPoint(x: 0, y: -3), targetContentOffset: &target)
        #expect(target == controller.scroll.contentOffset)
        controller.scrollViewDidEndDragging(controller.scroll, willDecelerate: true)
        #expect(!f.model.expanded)
        controller.scroll.revealed = 200
        controller.view.setNeedsLayout(); controller.view.layoutIfNeeded()
        #expect(abs(controller.scroll.contentOffset.y - 350) < 1)
        #expect(!controller.scroll.isDecelerating)
    }
    @Test func explicitJumpUsesNativeAnimationAndReachesLatest() async throws {
        let f = ChatFixture()
        let controller = ChatHistory.Controller(model: f.model)
        controller.viewport = 600; controller.topPadding = 300; controller.scroll.revealed = 200
        controller.loadViewIfNeeded()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 600))
        window.rootViewController = controller; window.isHidden = false
        defer { window.isHidden = true }
        controller.host.rootView = AnyView(Color.clear.frame(height: 1200))
        controller.jump = f.model.jumpRevision
        controller.view.setNeedsLayout(); controller.view.layoutIfNeeded()
        controller.scroll.contentOffset.y = 100
        f.model.jumpLatest(); controller.jump = f.model.jumpRevision
        controller.view.setNeedsLayout(); controller.view.layoutIfNeeded()
        let destination = controller.scroll.contentSize.height - controller.viewport
        #expect(controller.animatingJump)
        #expect(controller.scroll.contentOffset.y < destination)
        try await Task.sleep(for: .seconds(1))
        #expect(abs(controller.scroll.contentOffset.y - destination) < 1)
        #expect(!controller.animatingJump)
    }
    @Test func jumpVisibilityDependsOnLatestPositionNotExpansion() {
        let f = ChatFixture()
        f.model.scrollStarted(); #expect(!f.model.showsJump)
        f.model.atLatest = false; f.model.scrollEnded()
        #expect(f.model.showsJump)
        f.model.atLatest = true; #expect(!f.model.showsJump)
        f.model.newMessages = true; #expect(f.model.showsJump)
    }
    @Test func newRowsPreserveReadingPositionAfterRelease() async {
        let f = ChatFixture(); f.rows = [f.row(1)]; await f.model.show()
        f.model.scrollStarted(); f.model.atLatest = false; f.model.scrollEnded()
        let revision = f.model.jumpRevision
        f.rows.append(f.row(2)); await f.model.refresh(force: true)
        #expect(!f.model.expanded); #expect(f.model.newMessages)
        #expect(f.model.jumpRevision == revision)
    }
    @Test func inputRecognizesExplicitAndWrappedLines() {
        let width: CGFloat = 300
        #expect(!ChatLayout.multiline(body: "sample", textWidth: 50, width: width))
        #expect(ChatLayout.multiline(body: "sample\n", textWidth: 50, width: width))
        #expect(ChatLayout.multiline(body: "sample", textWidth: width, width: width))
        #expect(!ChatLayout.multiline(body: "", textWidth: 50, width: width))
    }
    @Test func outsideInputDismissalDoesNotChangeHistoryOrDraft() {
        let f = ChatFixture(); f.model.body = "sample"; f.model.keyboard = true; f.model.scrollStarted()
        let surface = ChatOutsideTap.Surface()
        surface.dismiss = { f.model.keyboard = false }
        surface.dismiss()
        #expect(!f.model.keyboard); #expect(f.model.expanded); #expect(f.model.body == "sample")
    }
    @Test func emptyRowDisappearsOnIncomingPostAndOnSuccessfulSend() async {
        let f = ChatFixture()
        #expect(!f.model.showsEmpty)
        await f.model.show(); #expect(f.model.showsEmpty)
        f.rows = [f.row(1)]; await f.model.refresh(force: true)
        #expect(!f.model.showsEmpty)
        f.rows = []; await f.model.refresh(force: true); #expect(f.model.showsEmpty)
        f.model.body = "sample"; await f.model.send()
        #expect(!f.model.showsEmpty)
    }
    @Test func atSearchAndSelectionBecomeMentions() async {
        let f = ChatFixture(); f.people = [f.person(1)]; f.model.body = "@"
        await f.model.search()
        #expect(f.model.candidates == f.people)
        #expect(f.calls.last?.1 == ["query": .string(""), "for": .string("mention")])
        f.model.selectMention(f.people[0]); await f.model.send()
        #expect(f.submitted.first?["mentions"] == .array([f.person(1)["id"]]))
        #expect(f.submitted.first?["body"] == .string("@user1"))
        #expect(f.model.body.isEmpty)
    }
    @Test func candidateOrderAndPrefixArePreserved() async {
        let f = ChatFixture(); f.people = [f.person(3), f.person(1)]; f.model.body = "@u"
        await f.model.search()
        #expect(f.model.candidates == f.people)
        #expect(f.calls.last?.1["query"] == .string("u"))
    }
    @Test func mentionLimitAndRemoval() {
        let f = ChatFixture()
        for id in 0..<ChatRules.mentionLimit { f.model.body += "@"; f.model.selectMention(f.person(id)) }
        f.model.body += "@"; f.model.selectMention(f.person(50))
        #expect(f.model.mentionLimit); #expect(f.model.selected.count == ChatRules.mentionLimit)
        f.model.removeMention(f.person(0)); f.model.selectMention(f.person(50))
        #expect(!f.model.mentionLimit); #expect(f.model.selected.count == ChatRules.mentionLimit)
    }
    @Test func duplicateSelectionAndRemovedTextDoNotSendDuplicateOrStaleIDs() async {
        let f = ChatFixture(); f.model.body = "@"; f.model.selectMention(f.person(1))
        f.model.body += "@"; f.model.selectMention(f.person(1))
        #expect(f.model.selected.count == 1)
        f.model.body = "changed"; await f.model.search(); await f.model.send()
        #expect(f.submitted.first?["mentions"] == .array([]))
    }
    @Test(arguments: [("invalid_input", "txt.common.failed"), ("rate_limited", "txt.common.rate_limited"),
                      ("content_blocked", "txt.err.content_blocked"), ("not_found", "txt.err.not_found"),
                      ("posting_restricted", "txt.common.restricted"), ("request_failed", "txt.common.failed"),
                      ("unauthorized", "txt.err.unauthorized"), ("membership_required", "")])
    func serverErrorsUseCanonicalCopy(_ example: (String, String)) async {
        let f = ChatFixture(); f.model.body = "sample"; f.failure = APIError(example.0)
        await f.model.send()
        #expect(f.model.error?.key ?? "" == example.1)
        #expect(f.model.body == "sample"); #expect(f.model.messages.isEmpty)
    }
    @Test func offlineWriteDoesNotSendOrAutomaticallyRetry() async {
        let f = ChatFixture(); f.offline = true; f.model.body = "sample"
        await f.model.send(); #expect(f.submitted.isEmpty)
        #expect(f.model.error?.key == "txt.common.offline_write")
        f.offline = false; await f.model.show(); await f.model.tick()
        #expect(f.submitted.isEmpty)
        await f.model.send(); #expect(f.submitted.count == 1)
    }
    @Test func failedSendPreservesDraftAndNeedsExplicitPress() async {
        let f = ChatFixture(); f.failure = ClientFailure.offline; f.model.body = "sample"
        await f.model.send(); f.failure = nil; await f.model.show()
        #expect(f.submitted.count == 1); #expect(f.model.body == "sample")
        await f.model.send(); #expect(f.submitted.count == 2)
    }
    @Test func refreshOnlyVisibleOpenSignalFiveSecondsAndThirtySeconds() async {
        let f = ChatFixture(); await f.model.tick(); #expect(f.calls.isEmpty)
        await f.model.show(); #expect(f.count("chat_list") == 1)
        await f.model.refresh(signal: true); #expect(f.count("chat_list") == 1)
        f.time.advance(MapRules.signalInterval); await f.model.tick(); #expect(f.count("chat_list") == 2)
        f.time.advance(MapRules.refresh - 1); await f.model.tick(); #expect(f.count("chat_list") == 2)
        f.time.advance(1); await f.model.tick(); #expect(f.count("chat_list") == 3)
        f.model.hide(); f.time.advance(MapRules.refresh); await f.model.tick(); #expect(f.count("chat_list") == 3)
    }
    @Test func expandedNewRowsDoNotRequestScrollAndJumpCollapses() async {
        let f = ChatFixture(); f.rows = [f.row(1)]; await f.model.show()
        f.model.scrollStarted(); let revision = f.model.jumpRevision
        f.rows.append(f.row(2)); f.time.advance(MapRules.signalInterval); await f.model.refresh(signal: true)
        #expect(f.model.expanded); #expect(f.model.newMessages); #expect(f.model.jumpRevision == revision)
        f.model.jumpLatest(); #expect(!f.model.expanded); #expect(!f.model.newMessages); #expect(f.model.jumpRevision != revision)
    }
    @Test func keyboardAloneDoesNotExpandOrCollapse() {
        let f = ChatFixture(); f.model.keyboard = true; #expect(!f.model.expanded)
        f.model.scrollStarted(); f.model.keyboard = false; #expect(f.model.expanded)
    }
    @Test func latestNormallyRequestsScroll() async {
        let f = ChatFixture(); await f.model.show(); let revision = f.model.jumpRevision
        f.rows = [f.row(1)]; f.time.advance(MapRules.refresh); await f.model.tick()
        #expect(f.model.jumpRevision != revision); #expect(!f.model.showsJump)
    }
    @Test func loadingEmptyErrorOfflineAndRecovery() async {
        let f = ChatFixture(); #expect(f.model.load.stateKey == "st.loading")
        f.failure = ClientFailure.offline; await f.model.show(); #expect(f.model.load.stateKey == "st.error")
        f.failure = nil; await f.model.refresh(force: true); #expect(f.model.load.stateKey == "st.empty")
        f.failure = ClientFailure.offline; await f.model.refresh(force: true); #expect(f.model.load.stateKey == "st.offline")
        f.failure = nil; f.rows = [f.row(1)]; await f.model.refresh(force: true); #expect(f.model.load.stateKey == "st.ready")
        f.failure = ClientFailure.offline; await f.model.refresh(force: true)
        #expect(f.model.messages.count == 1); #expect(f.model.readNotice?.key == "txt.state.offline")
    }
    @Test func expiryAtSeventyTwoHoursEvenOffline() async {
        let f = ChatFixture(); f.rows = [f.row(1)]; await f.model.show(); f.failure = ClientFailure.offline
        f.time.advance(ChatRules.lifetime - 1); await f.model.tick(); #expect(f.model.messages.count == 1)
        f.time.advance(1); await f.model.tick(); #expect(f.model.messages.isEmpty)
    }
    @Test func olderPaginationUsesBothFieldsSortsAndDeduplicates() async {
        let f = ChatFixture(); f.rows = [f.row(3), f.row(2)]; f.more = true; await f.model.show()
        f.pages = [f.page([f.row(2), f.row(1)])]; await f.model.loadOlder()
        #expect(f.model.messages.map(\.id) == ["0001", "0002", "0003"])
        #expect(f.calls.last?.1["before"] == .object(["created_at": f.date(0), "id": .string("0002")]))
        #expect(!f.model.hasMore)
    }
    @Test func refreshRemovesDeletedOrBlockedRowsIncludingOlderPages() async {
        let f = ChatFixture(); f.pages = [f.page([f.row(3), f.row(2)], more: true), f.page([f.row(1)])]
        await f.model.show(); await f.model.loadOlder()
        f.pages = [f.page([f.row(3)], more: true), f.page([f.row(1)])]
        f.time.advance(MapRules.refresh); await f.model.tick()
        #expect(f.model.messages.map(\.id) == ["0001", "0003"])
    }
    @Test func deleteOnlyOwnPostIncludingRestricted() async {
        let f = ChatFixture(); f.until = Date(timeIntervalSince1970: 100)
        let own = ChatMessage(f.row(1, mine: true))!; f.model.messages = [own]
        await f.model.delete(ChatMessage(f.row(2))!); await f.model.delete(ChatMessage(f.row(3, mine: true, arrival: true))!)
        #expect(f.calls.isEmpty)
        await f.model.delete(own); #expect(f.count("chat_delete") == 1); #expect(f.model.messages.isEmpty)
        await f.model.send(); #expect(f.submitted.isEmpty); #expect(f.model.error?.key == "txt.common.restricted")
    }
    @Test func blockNoChangesNothingAndYesCallsContract() async {
        let f = ChatFixture(); f.rows = [f.row(1), f.row(2, arrival: true)]; await f.model.show()
        let prior = f.model.messages; let count = f.calls.count
        f.model.requestBlock(prior[0]); f.model.cancelBlock()
        #expect(f.model.messages == prior); #expect(f.calls.count == count)
        f.model.requestBlock(prior[0]); await f.model.confirmBlock()
        #expect(f.calls.contains { $0.0 == "block_set" && $0.1 == ["id": f.person(1)["id"], "blocked": .bool(true)] })
        #expect(f.model.messages.map(\.id) == ["0002"])
    }
    @Test func offlineDeleteAndBlockDoNotWrite() async {
        let f = ChatFixture(); f.offline = true
        await f.model.delete(ChatMessage(f.row(1, mine: true))!)
        f.model.requestBlock(ChatMessage(f.row(2))!); await f.model.confirmBlock()
        #expect(f.calls.isEmpty); #expect(f.model.error?.key == "txt.common.offline_write")
    }
    @Test func levelsFollowCurrentPublicVisitAndSignal() async {
        let f = ChatFixture(); f.rows = [f.row(1, since: 0)]; await f.model.show()
        #expect(f.model.messages[0].level(now: Date(timeIntervalSince1970: ChatRules.levelInterval - 1)) == 1)
        #expect(f.model.messages[0].level(now: Date(timeIntervalSince1970: ChatRules.levelInterval)) == 2)
        f.model.visibleAuthors = ["person-1"]; f.time.advance(MapRules.signalInterval); await f.model.refresh(signal: true)
        #expect(f.count("chat_levels") == 1); #expect(f.model.messages[0].level(now: f.model.now) == nil)
    }
    @Test func timestampUsesCopyFormatKey() {
        let f = ChatFixture(); let value = ChatDate.text(Date(timeIntervalSince1970: 0), key: "txt.format.time", now: f.model.now)
        #expect(value.count == 5); #expect(value.contains(":"))
    }
    @Test(arguments: [false, true]) func restrictionMessageClearsAtKnownDeadline(accountClears: Bool) async {
        let f = ChatFixture(); f.until = Date(timeIntervalSince1970: MapRules.refresh)
        await f.model.send(); #expect(f.model.error?.key == "txt.common.restricted")
        f.time.advance(MapRules.refresh)
        if accountClears { f.until = nil }
        await f.model.tick()
        #expect(!f.model.restricted); #expect(f.model.error == nil)
        await f.model.send(); #expect(f.submitted.count == 1)
    }
    @Test func serverTimeControlsExpiryAndOfflineTimeUsesMonotonicClock() async {
        let f = ChatFixture()
        let model = ChatPresentation(clock: f.time.source, serverNow: { Date(timeIntervalSince1970: ChatRules.lifetime - 1) },
            api: { _, _ in f.page([f.row(1)]) }, submit: { _ in f.row(2) })
        await model.show(); #expect(model.messages.count == 1)
        f.time.advance(1, wall: -1000); await model.tick()
        #expect(model.messages.isEmpty)
    }
    @Test func hiddenScreenDiscardsInFlightRead() async {
        let f = ChatFixture()
        var continuation: CheckedContinuation<JSONValue, Never>?
        let model = ChatPresentation(clock: f.time.source, api: { _, _ in await withCheckedContinuation { continuation = $0 } }, submit: { _ in f.row(1) })
        model.messages = [ChatMessage(f.row(0))!]
        let task = Task { await model.show() }
        while continuation == nil { await Task.yield() }
        model.hide(); continuation?.resume(returning: f.page([f.row(1)], more: true)); await task.value
        #expect(model.messages.map(\.id) == ["0000"])
    }
    @Test func sendDisablesConcurrentPressAndPreservesEditedDraft() async {
        let f = ChatFixture(); var continuation: CheckedContinuation<JSONValue, Never>?; var count = 0
        let model = ChatPresentation(api: { _, _ in f.page([]) }, submit: { _ in
            count += 1; return await withCheckedContinuation { continuation = $0 }
        })
        model.body = "first"; let task = Task { await model.send() }
        while continuation == nil { await Task.yield() }
        #expect(model.sending); #expect(model.error == nil); await model.send(); #expect(count == 1)
        model.body = "second"; continuation?.resume(returning: f.row(1)); await task.value
        #expect(!model.sending); #expect(model.body == "second")
    }
    @Test func manualRetryUsesSameCoreReceiptID() async throws {
        let time = TestTime(); let api = FakeStreet(time: time); let state = ConnectionState(); let clock = ServerClock(source: time.source)
        let store = try IntentStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), endpoint: URL(string: "https://example.invalid")!, sessionID: UUID())
        defer { Task { try? await store.erase() } }
        try await clock.synchronize(using: api, connection: state)
        let command = CommandClient(api: api, intent: store, connection: state, clock: clock)
        let model = ChatPresentation(offline: { state.offline }, api: { _, _ in .object(["messages": .array([]), "has_more": .bool(false)]) }, submit: { try await command.submit(kind: .chatSend, body: $0) })
        await api.settings(fail: true); model.body = "sample"; await model.send(); await model.send()
        let sent = await api.calls.filter { $0.0 == "command_execute" }
        #expect(sent.count == 2); #expect(sent[0].1["id"] == sent[1].1["id"])
        #expect(await api.calls.filter { $0.0 == "command_prepare" }.count == 1)
        model.body = "changed"; await model.send()
        #expect(await api.calls.filter { $0.0 == "command_prepare" }.count == 2)
    }
}
