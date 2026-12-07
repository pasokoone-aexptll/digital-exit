import Foundation
import Testing
import SwiftUI
import MapKit
@testable import DigitalExit

actor MapTestAPI {
    var calls: [String] = []
    var fails = false
    var presence: JSONValue = .object(["count": .number(0), "groups": .array([])])
    var pins: JSONValue = .object(["pins": .array([])])
    func fail(_ value: Bool) { fails = value }
    func called(_ operation: String) -> Int { calls.filter { $0 == operation }.count }
    func call(_ operation: String) throws -> JSONValue {
        calls.append(operation)
        if fails { throw ClientFailure.offline }
        switch operation {
        case "presence_get": return presence
        case "pin_list": return pins
        default: return .object(["area": .null, "stickers": .array([]), "my_visit_count": .number(0)])
        }
    }
}
actor MapTestSleeper {
    var durations: [TimeInterval] = []
    var waiter: CheckedContinuation<Void, Never>?
    func sleep(_ seconds: TimeInterval) async {
        durations.append(seconds)
        await withCheckedContinuation { waiter = $0 }
    }
    func release() { waiter?.resume(); waiter = nil }
    func count() -> Int { durations.count }
}
@MainActor struct P30MapTests {
    @Test(arguments: [false, true]) func draftMarkerHidesEmptyBubble(recruiting: Bool) throws {
        func marker(_ text: String, preview: Bool = true) -> PinMarker {
            PinMarker(recruiting: recruiting, photo: Image(systemName: "person"), host: "sample", bodyText: text,
                      arrived: [], count: 0, capacity: nil, onSelect: {}, preview: preview)
        }
        #expect(!marker("").showsBubble)
        #expect(!marker(" \n ").showsBubble)
        #expect(marker("本文").showsBubble)
        #expect(marker("", preview: false).showsBubble)
        // 空の通常 PIN は写真だけの高さ。募集 PIN も吹き出しで接地点を動かさない。
        let empty = try #require(ImageRenderer(content: marker("")).uiImage)
        if recruiting { #expect(empty.size.height == MapPinGeometry.materialHeight) }
        else { #expect(empty.size.height == MarkerPhoto.outer) }
    }

    @Test func previewBubbleRetainsNormalOpacityAndOutlineIncludesTail() throws {
        func pixels(preview: Bool) throws -> (Int, Int, [UInt8]) {
            let renderer = ImageRenderer(content: MarkerBubble(text: "本文", recruiting: true, preview: preview))
            renderer.scale = 2
            let image = try #require(renderer.uiImage?.cgImage)
            var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
            let context = try #require(CGContext(data: &bytes, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return (image.width, image.height, bytes)
        }
        let normal = try pixels(preview: false), preview = try pixels(preview: true)
        #expect(normal.0 == preview.0 && normal.1 == preview.1)
        // 内部の塗りの alpha は通常と一致し、薄い印の alpha を継承しない。
        let interior = (normal.0 * 14 + normal.0 / 2) * 4 + 3
        #expect(normal.2[interior] == preview.2[interior])
        #expect(preview.2[interior] > 200)
        let tailRows = 0..<Int(BubbleTail.triangle.height * 2)
        #expect(tailRows.contains { y in
            (0..<normal.0).contains { x in
                let index = (y * normal.0 + x) * 4 + 3
                return preview.2[index] > normal.2[index]
            }
        })
    }

    @Test(arguments: [false, true]) func entryExitRetainsFillInnerShadowAndWhiteRim(success: Bool) throws {
        let renderer = ImageRenderer(content: EntryExitIcon(success: success).background(.black))
        renderer.scale = 3
        let rendered = try #require(renderer.uiImage?.cgImage)
        #expect(rendered.width == Int(EntryExitStyle.side * renderer.scale))
        #expect(rendered.height == rendered.width)
        var pixels = [UInt8](repeating: 0, count: rendered.width * rendered.height * 4)
        let context = try #require(CGContext(data: &pixels, width: rendered.width, height: rendered.height, bitsPerComponent: 8,
                                            bytesPerRow: rendered.width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(rendered, in: CGRect(x: 0, y: 0, width: rendered.width, height: rendered.height))
        func pixel(_ x: Double, _ y: Double, _ channel: Int = 0) -> Int {
            Int(pixels[(Int(y * Double(rendered.height)) * rendered.width + Int(x * Double(rendered.width))) * 4 + channel])
        }
        // 同じ左柱の内側・上端・白ふちを比較する。単色への退行と外側への影漏れを検出する。
        let middle = pixel(0.13, 0.5)
        #expect(pixel(0.13, 0.015) < middle)
        #expect(pixel(0.004, 0.5) > middle)
        #expect(pixel(0.5, 0.15) == 0)
        if success {
            #expect(pixel(0.13, 0.5, 1) > middle)
            #expect(pixel(0.13, 0.5, 1) > pixel(0.13, 0.5, 2))
        } else {
            #expect(abs(middle - Int(255 * EntryExitStyle.readingOpacity)) <= 2)
            #expect(middle == pixel(0.13, 0.5, 1))
        }
    }

    @Test func presenceStackKeepsEveryMemberInsideTheFigmaFootprint() {
        for count in [1, 2, 4, 20] {
            let size = PresenceStackGeometry.size(count: count)
            let offsets = (0..<count).map { PresenceStackGeometry.offset(index: $0, count: count) }
            #expect(Set(offsets.map(\.width)).count == count)
            #expect(offsets.allSatisfy { $0.width + PresenceStackGeometry.side <= size.width && $0.height + PresenceStackGeometry.side <= size.height })
            #expect(size.width <= PresenceStackGeometry.side + PresenceStackGeometry.spread.width)
        }
    }
    @Test func presencePhotoKeepsItsCenterSharp() throws {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let source = UIGraphicsImageRenderer(size: CGSize(width: 58, height: 58), format: format).image { context in
            UIColor.black.setFill(); context.fill(CGRect(x: 0, y: 0, width: 58, height: 58))
            UIColor.white.setFill(); context.fill(CGRect(x: 29, y: 0, width: 29, height: 58))
        }
        let renderer = ImageRenderer(content: PresenceIcon(image: Image(uiImage: source), side: PresenceStackGeometry.side))
        renderer.scale = 1
        let rendered = try #require(renderer.uiImage?.cgImage)
        var pixels = [UInt8](repeating: 0, count: rendered.width * rendered.height * 4)
        let context = try #require(CGContext(data: &pixels, width: rendered.width, height: rendered.height, bitsPerComponent: 8,
                                            bytesPerRow: rendered.width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(rendered, in: CGRect(x: 0, y: 0, width: rendered.width, height: rendered.height))
        let center = rendered.width / 2
        // 画像中央の白黒の境界がぼかされず、リングの処理から独立している。
        #expect(pixels[(center * rendered.width + center - 2) * 4] < 10)
        #expect(pixels[(center * rendered.width + center + 2) * 4] > 245)
    }
    @Test func recruitingContactDoesNotMoveWhenBubbleWidthChanges() throws {
        for body in ["sample", "sample sample sample"] {
            let marker = PinMarker(recruiting: true, photo: Image(uiImage: UIImage()), host: "sample", bodyText: body,
                                   arrived: [], count: 0, capacity: nil, onSelect: {})
            let image = try #require(ImageRenderer(content: marker).uiImage)
            #expect(image.size == CGSize(width: MapPinGeometry.materialWidth, height: MapPinGeometry.materialHeight))
        }
        #expect(abs(MapPinGeometry.materialHeight * (1 - MapPinGeometry.contactAnchor.y) - MapPinGeometry.contactInset) < 0.000001)
    }
    @Test func mapPressFeedbackIsImmediateOnceAndResetsOnRelease() {
        var impacts: [Bool] = []
        let screen = model(feedback: { impacts.append($0) })
        var press = MapPressState()
        for _ in 0..<3 { // PIN・気配・ステッカーの共通入力経路。
            press.update(true, feedback: screen.touchDown)
            #expect(press.scale == MapObjectStyle.pressedScale)
            press.update(true, feedback: screen.touchDown)
            press.update(false, feedback: screen.touchDown)
            #expect(press.scale == 1)
        }
        #expect(impacts == [false, false, false])
    }
    @Test func presenceShortPressDoesNotExpandAndLongPressDoes() {
        let screen = model()
        screen.presenceTapped(0); #expect(screen.expanded == nil)
        screen.presenceLongPressed(0); #expect(screen.expanded == 0)
        screen.backgroundTapped(); #expect(screen.expanded == nil)
    }
    @Test func zoomScaleHasSmoothBoundsAndStrongMiddleResponse() {
        let reference = MapObjectStyle.referenceDistance
        let scale = MapObjectStyle.scale
        #expect(abs(scale(reference) - 1) < 0.000001)
        let distances = (0...100).map { reference * pow(2, Double($0 - 50) / 5) }
        let scales = distances.map(scale)
        #expect(scales.allSatisfy { $0 >= MapObjectStyle.minimum && $0 <= MapObjectStyle.maximum })
        #expect(zip(scales, scales.dropFirst()).allSatisfy { $0 > $1 })
        let middle = scale(reference / 2) - scale(reference * 2)
        #expect(middle > scale(reference / 100) - scale(reference / 25))
        #expect(middle > scale(reference * 25) - scale(reference * 100))
    }
    @Test func smallerZoomReducesBoundaryCornerRounding() {
        let points = [CGPoint.zero, CGPoint(x: 200, y: 0), CGPoint(x: 200, y: 200), CGPoint(x: 0, y: 200)]
        let low = StreetBoundaryStyle.path(points, scale: MapObjectStyle.minimum)
        let high = StreetBoundaryStyle.path(points, scale: MapObjectStyle.maximum)
        #expect(low.contains(CGPoint(x: 10, y: 10)))
        #expect(!high.contains(CGPoint(x: 10, y: 10)))
    }
    @Test func locateFailureUsesShortCanonicalCopy() {
        #expect(Copy("txt.map.locate_failed").text == "現在地を取得できませんでした")
    }
    @Test func boundaryRoundsOnlyTheDrawingAndCloses() {
        let vertices = [CGPoint(x: 0, y: 0), CGPoint(x: 200, y: 0), CGPoint(x: 200, y: 200), CGPoint(x: 0, y: 200)]
        let path = StreetBoundaryStyle.path(vertices)
        let samples = StreetBoundaryStyle.samples(vertices)
        #expect(samples.first == samples.last)
        #expect(samples.allSatisfy { $0.x >= 0 && $0.x <= 200 && $0.y >= 0 && $0.y <= 200 })
        #expect(vertices[0] == .zero)
        #expect(path.boundingRect == CGRect(x: 0, y: 0, width: 200, height: 200))
        #expect(path.contains(CGPoint(x: 100, y: 100)))
        #expect(!path.contains(CGPoint(x: 1, y: 1)))
        #expect(path.contains(CGPoint(x: StreetBoundaryStyle.radius, y: 1)))
    }
    @Test func boundaryHandlesShortEdgesAndMissingArea() {
        #expect(StreetBoundaryStyle.path([]).isEmpty)
        let path = StreetBoundaryStyle.path([.zero, CGPoint(x: 4, y: 0), CGPoint(x: 4, y: 4), CGPoint(x: 0, y: 4)])
        #expect(abs(path.boundingRect.minX) < 0.000001)
        #expect(abs(path.boundingRect.minY) < 0.000001)
        #expect(abs(path.boundingRect.width - 4) < 0.000001)
        #expect(abs(path.boundingRect.height - 4) < 0.000001)
        #expect(path.contains(CGPoint(x: 2, y: 2)))
    }
    func model(_ visit: VisitCoordinator? = nil, clock: ClockSource = .continuous, api: MapTestAPI = MapTestAPI(),
               source: FakeLocationSource = FakeLocationSource(), sleeper: MapTestSleeper? = nil,
               feedback: @escaping @MainActor (Bool) -> Void = { _ in }) -> MapPresentation {
        MapPresentation(visit: visit, locator: MapLocator(source: source, clock: clock, sleep: { _ in }), clock: clock,
                        fetch: { try await api.call($0) }, sleep: { seconds in if let sleeper { await sleeper.sleep(seconds) } }, feedback: feedback)
    }
    func until(_ condition: () async -> Bool) async {
        for _ in 0..<1000 { if await condition() { return }; await Task.yield() }
        Issue.record("condition did not complete")
    }
    func date(_ date: Date) -> JSONValue { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return .string(f.string(from: date)) }
    @Test func noPresenceWhileHiddenAndOnlyOpenOrThirtySeconds() async {
        let api = MapTestAPI(), time = TestTime(), m = model(clock: TestTime().source)
        await m.tick()
        let screen = model(clock: time.source, api: api)
        await screen.tick(); #expect(await api.called("presence_get") == 0)
        await screen.show(); #expect(await api.called("presence_get") == 1)
        time.advance(MapRules.refresh - 0.01); await screen.tick(); #expect(await api.called("presence_get") == 1)
        time.advance(0.01); await screen.tick(); #expect(await api.called("presence_get") == 2)
        screen.hide(); time.advance(MapRules.refresh); await screen.tick(); #expect(await api.called("presence_get") == 2)
        await screen.show(); #expect(await api.called("presence_get") == 3)
    }
    @Test func signalRefreshesPinsButNeverPresenceAndThrottles() async {
        let api = MapTestAPI(), time = TestTime(), m = model(clock: TestTime().source)
        _ = m
        let screen = model(clock: time.source, api: api); await screen.show()
        await screen.refresh(signal: true); #expect(await api.called("pin_list") == 1)
        time.advance(MapRules.signalInterval); await screen.refresh(signal: true)
        #expect(await api.called("pin_list") == 2); #expect(await api.called("presence_get") == 1)
        time.advance(MapRules.refresh); await screen.refresh(signal: true)
        #expect(await api.called("presence_get") == 1)
    }
    @Test func unjoinedStillFetchesStreetPresenceAndPins() async {
        let api = MapTestAPI(), screen = model(api: api); await screen.show()
        #expect(await api.called("street_get") == 1); #expect(await api.called("presence_get") == 1); #expect(await api.called("pin_list") == 1)
        #expect(screen.visit == nil)
    }
    @Test func opacityBoundaries() {
        let start = Date(timeIntervalSince1970: 0), end = start.addingTimeInterval(MapRules.presenceLifetime)
        #expect(MapPresentation.opacity(expires: end, now: start) == 1)
        #expect(MapPresentation.opacity(expires: end, now: start.addingTimeInterval(MapRules.fadeAfter)) == 1)
        #expect(abs(MapPresentation.opacity(expires: end, now: start.addingTimeInterval((MapRules.fadeAfter + MapRules.presenceLifetime)/2)) - (1 + MapRules.minimumOpacity)/2) < 0.000001)
        #expect(MapPresentation.opacity(expires: end, now: end) == 0)
    }
    @Test func newestMemberControlsGroupOpacityAndOfflineExpiry() {
        let screen = model(); screen.now = Date(timeIntervalSince1970: 0); let old = screen.now.addingTimeInterval(1), fresh = screen.now.addingTimeInterval(MapRules.presenceLifetime)
        screen.presence = .object(["groups": .array([.object(["members": .array([.object(["expires_at": date(old)]), .object(["expires_at": date(fresh)])])])])])
        #expect(screen.opacity(screen.groups[0]) == 1)
        screen.now = fresh; #expect(screen.groups.isEmpty)
    }
    @Test func expiredPinsDisappearWithoutNetwork() {
        let screen = model(), expiry = Date(timeIntervalSince1970: 0)
        screen.pins = .object(["pins": .array([.object(["expires_at": date(expiry)])])])
        screen.now = expiry.addingTimeInterval(-1); #expect(screen.activePins.count == 1)
        screen.now = expiry; #expect(screen.activePins.isEmpty)
    }
    @Test func failureKeepsFetchedValuesAndShowsOfflineToast() async {
        let api = MapTestAPI(), time = TestTime(), screen = model(clock: TestTime().source)
        _ = screen
        let m = model(clock: time.source, api: api); await m.show(); let before = m.presence
        await api.fail(true); time.advance(MapRules.refresh); await m.tick()
        #expect(m.presence == before); #expect(m.load.stateKey == "st.offline"); #expect(m.notice?.key == "txt.state.offline")
    }
    @Test func loadingEmptyErrorAndRecovery() async {
        let api = MapTestAPI(), time = TestTime(), screen = model(clock: time.source, api: api)
        #expect(screen.load.stateKey == "st.loading")
        await api.fail(true); await screen.show(); #expect(screen.load.stateKey == "st.error")
        await api.fail(false); time.advance(MapRules.refresh); await screen.tick(); #expect(screen.load.stateKey == "st.empty")
    }
    @Test func expandAndCloseAndDefaultIconHasNoReport() {
        let screen = model(); screen.expand(1); #expect(screen.expanded == 1)
        screen.backgroundTapped(); #expect(screen.expanded == nil)
        #expect(!MapPresentation.reportable(.object(["icon_id": .null])))
        #expect(MapPresentation.reportable(.object(["icon_id": .id(UUID()), "icon_version": .number(1)])))
    }
    @Test func closeBeforeEntryTaskStartsDoesNotAskPermissionOrSend() async throws {
        let (visit, api, store, source, nfc, time) = try P24VisitTests().fixture()
        let screen = model(visit, clock: time.source)
        screen.requestSwitch(review: false); screen.closeEntry()
        await until { !screen.entryBusy }
        #expect(source.requests == 0); #expect(nfc.reads == 0)
        #expect(await api.bodies("checkin_prepare").isEmpty)
        #expect(try await store.read().attempt == nil)
    }
    @Test(arguments: ["permission", "nfc", "clock"])
    func closeBeforeSendingStopsWaitAndLeavesNoEntry(stage: String) async throws {
        let (visit, api, store, source, nfc, time) = try P24VisitTests().fixture()
        source.waitsForPermission = stage == "permission"
        nfc.waitsForRead = stage == "nfc"
        if stage == "clock" { await api.hold("time") }
        let screen = model(visit, clock: time.source)
        screen.requestSwitch(review: false)
        if stage == "permission" { await until { source.permissionWaiter != nil } }
        if stage == "nfc" { await until { nfc.waiter != nil } }
        if stage == "clock" { await until { await api.bodies("time").count == 1 } }
        screen.closeEntry()
        #expect(!screen.entryVisible)
        #expect(source.permissionWaiter == nil); #expect(nfc.waiter == nil)
        if stage == "clock" { await api.release() }
        await until { !screen.entryBusy }
        #expect(await api.bodies("checkin_prepare").isEmpty)
        #expect(await api.bodies("checkin_commit").isEmpty)
        #expect(await api.bodies("checkin_cancel").isEmpty)
        let saved = try await store.read()
        #expect(saved.attempt == nil); #expect(saved.visit == nil); #expect(saved.exit == nil)
        #expect(visit.observer == nil); #expect(!visit.showsJoined)
        #expect(visit.messageKey == nil); #expect(visit.entryState == nil)
        if stage == "permission" { #expect(nfc.reads == 0); #expect(source.permissionCancels == 1) }
        if stage == "nfc" { #expect(nfc.cancels == 1) }
        // 取り消したあとにもう一度入れる。
        source.waitsForPermission = false; nfc.waitsForRead = false
        screen.requestSwitch(review: false)
        await until { !screen.entryBusy }
        #expect(visit.showsJoined)
    }
    @Test(arguments: ["checkin_prepare", "checkin_commit"])
    func closeAfterSendingOnlyHidesSheetAndFinishes(operation: String) async throws {
        let (visit, api, store, source, nfc, time) = try P24VisitTests().fixture()
        await api.hold(operation)
        let screen = model(visit, clock: time.source)
        screen.requestSwitch(review: false)
        await until { await api.bodies(operation).count == 1 }
        screen.closeEntry(); #expect(!screen.entryVisible)
        #expect(source.permissionCancels == 0); #expect(nfc.cancels == 0)
        await api.release(); await until { !screen.entryBusy }
        #expect(visit.showsJoined); #expect(visit.observer != nil)
        #expect(await api.bodies("checkin_commit").count == 1)
        #expect(await api.bodies("checkin_cancel").isEmpty)
        let saved = try await store.read()
        #expect(saved.attempt == nil); #expect(saved.visit != nil)
        #expect(!screen.entryVisible); #expect(screen.entryStatus == "entry.st.success")
    }
    @Test func permissionDenialUsesCoreAndDoesNotReadNFC() async throws {
        let (visit, api, _, source, nfc, time) = try P24VisitTests().fixture(); source.allowed = false
        let screen = model(visit, clock: time.source); screen.entryVisible = true; await screen.runEntry()
        #expect(screen.entryStatus == "entry.st.location_denied"); #expect(nfc.reads == 0)
        #expect(await api.bodies("checkin_prepare").isEmpty)
    }
    @Test func entryWaitsFromNFCStartAndCloseDoesNotCancelCoreOrObservation() async throws {
        let (visit, api, _, source, _, time) = try P24VisitTests().fixture()
        let sleeper = MapTestSleeper(); var feedback: [Bool] = []
        let screen = model(visit, clock: time.source, sleeper: sleeper, feedback: { feedback.append($0) })
        screen.requestSwitch(review: false)
        await until { await sleeper.count() == 1 }
        #expect(visit.nfcStartedAt == time.source.monotonic())
        #expect(screen.entryStatus == "entry.st.reading"); #expect(visit.observer != nil)
        #expect(await sleeper.durations == [MapRules.entryMinimum])
        let stops = source.stops
        screen.closeEntry(); #expect(!screen.entryVisible)
        time.advance(MapRules.entryMinimum); await sleeper.release()
        await until { await sleeper.count() == 2 }
        #expect(screen.entryStatus == "entry.st.success"); #expect(feedback == [true])
        #expect(await sleeper.durations == [MapRules.entryMinimum, MapRules.entryResultDuration])
        #expect(await api.bodies("checkin_cancel").isEmpty); #expect(visit.showsJoined); #expect(source.stops == stops)
        await sleeper.release(); await until { !screen.entryBusy }; #expect(!screen.entryVisible)
    }
    @Test func nfcFailureShowsCorrectCopyThenCloses() async throws {
        let (visit, _, _, _, nfc, time) = try P24VisitTests().fixture(); nfc.result = .failed
        let sleeper = MapTestSleeper(), screen = model(visit, clock: time.source, sleeper: sleeper)
        screen.requestSwitch(review: false); await until { await sleeper.count() == 1 }
        #expect(screen.entryCopy.key == "txt.entry.nfc_failed"); #expect(await sleeper.durations == [MapRules.entryResultDuration])
        await sleeper.release(); await until { !screen.entryBusy }; #expect(!screen.entryVisible)
    }
    @Test func networkFailureUsesCoreStateAndCopy() async throws {
        let (visit, api, _, _, nfc, time) = try P24VisitTests().fixture(); await api.setOffline(true)
        let screen = model(visit, clock: time.source); await screen.runEntry()
        #expect(nfc.reads == 1); #expect(screen.entryCopy.key == "txt.entry.network_failed")
        #expect(MapPresentation.stateToast(visit.state)?.key == "txt.state.offline")
    }
    @Test func nativeCancelIsNotAnError() async throws {
        let (visit, _, _, _, nfc, time) = try P24VisitTests().fixture(); nfc.result = .canceled
        let screen = model(visit, clock: time.source); screen.entryVisible = true; await screen.runEntry()
        #expect(!screen.entryVisible); #expect(visit.entryState == nil)
    }
    @Test func reviewWaitsForExplicitButtonThenCallsCoreReviewWithoutNFC() async throws {
        let (visit, api, _, source, nfc, time) = try P24VisitTests().fixture(review: true)
        let screen = model(visit, clock: time.source); screen.requestSwitch(review: true)
        #expect(screen.entryStatus == "entry.st.review"); #expect(await api.bodies("checkin_prepare_review").isEmpty)
        await screen.runEntry(); #expect(await api.bodies("checkin_prepare_review").count == 1); #expect(nfc.reads == 0); #expect(source.requests == 1)
    }
    @Test func exitCancelChangesNoVisitOrIntentOrAPI() async throws {
        let (visit, api, store, _, _, time) = try P24VisitTests().fixture(); await visit.enter()
        let screen = model(visit, clock: time.source), before = try await store.read()
        screen.requestSwitch(review: false); #expect(screen.exitVisible)
        screen.cancelExit(); #expect(!screen.exitVisible); #expect(visit.showsJoined)
        #expect(try await store.read() == before); #expect(await api.bodies("visit_end").isEmpty)
    }
    @Test func offlineExitImmediatelyShowsOutAndResumeSendsEnd() async throws {
        let (visit, api, _, _, _, time) = try P24VisitTests().fixture(); await visit.enter(); await api.setOffline(true)
        let screen = model(visit, clock: time.source); await screen.confirmExit()
        #expect(!visit.showsJoined); #expect(MapPresentation.stateToast(visit.state)?.key == "txt.state.exit_pending")
        await api.setOffline(false); await visit.resume(); #expect(await api.bodies("visit_end").count == 2)
    }
    @Test func ghostActionsUseCoreAndWaitForFreshPublicPosition() async throws {
        let (visit, api, _, _, _, time) = try P24VisitTests().fixture(); await visit.enter()
        let screen = model(visit, clock: time.source); await screen.selectGhost(true)
        #expect(await api.bodies("presence_mode_set").count == 1); #expect(visit.ghost)
        await screen.selectGhost(false); #expect(visit.state == .switchingToPublic)
        #expect(await api.bodies("presence_mode_set").count == 1)
    }
    @Test func locateDoesNotEnterOrCallServerAndUsesTimeout() async {
        let api = MapTestAPI(), source = FakeLocationSource(), screen = model(api: api, source: source)
        await screen.locate(review: false)
        #expect(screen.locateFailed); #expect(screen.notice?.key == "txt.map.locate_failed")
        #expect(await api.calls.isEmpty); #expect(source.requests == 1); #expect(source.stops == 1)
    }
    @Test func pinTapHasLightFeedback() {
        var feedback: [Bool] = []; let screen = model(feedback: { feedback.append($0) })
        screen.selectPin(); #expect(feedback == [false])
    }
    @Test func quietStatesHaveNoToastAndDeviceFailuresHaveCanonicalCopy() {
        for state: VisitLocationState in [.notJoined, .observing, .ghost, .switchingToGhost, .switchingToPublic] { #expect(MapPresentation.stateToast(state) == nil) }
        for state: VisitLocationState in [.otherDevice, .offline, .expired, .ended, .noLocation, .permissionLost, .checkRequired, .updateFailed, .exiting] {
            #expect(MapPresentation.stateToast(state)?.key == state.messageKey)
        }
    }
    @Test func pushAndRealtimeOfflineReachMapToast() {
        let screen = model(), push = PushCoordinator(device: FakePush(), api: PushAPI())
        push.mapVisible = true; push.presented(kind: "pin_changed")
        #expect(screen.toast(offline: false, external: push.mapToastKey)?.key == "txt.map.pin_changed")
        #expect(screen.toast(offline: true, external: push.mapToastKey)?.key == "txt.state.offline")
    }
    @Test func slowSuccessfulEntryDoesNotWaitAnotherMinimum() async throws {
        let (visit, api, _, _, _, time) = try P24VisitTests().fixture()
        await api.hold("checkin_prepare")
        let sleeper = MapTestSleeper(), screen = model(visit, clock: time.source, sleeper: sleeper)
        screen.requestSwitch(review: false)
        await until { await api.bodies("checkin_prepare").count == 1 }
        time.advance(MapRules.entryMinimum); await api.release()
        await until { await sleeper.count() == 1 }
        #expect(screen.entryStatus == "entry.st.success")
        #expect(await sleeper.durations == [MapRules.entryResultDuration])
        await sleeper.release(); await until { !screen.entryBusy }
    }
    @Test func savedAttemptUsesCoreWithoutAnotherNFCRead() async throws {
        let (visit, api, store, _, nfc, time) = try P24VisitTests().fixture()
        let attempt = await api.attempt; try await store.update { $0.attempt = attempt }
        let screen = model(visit, clock: time.source); await screen.runEntry()
        #expect(nfc.reads == 0); #expect(await api.bodies("checkin_commit").count == 1)
        #expect(screen.entryStatus == "entry.st.success")
    }
    @Test func errorWordsAndEntryCopy() {
        #expect(MapPresentation.errorCopy("inactive_sticker").key == "txt.entry.sticker_inactive")
        #expect(MapPresentation.errorCopy("area_unpublished").key == "txt.map.area_unpublished")
        #expect(MapPresentation.errorCopy("rate_limited").key == "txt.common.rate_limited")
        #expect(MapPresentation.readFailure(ClientFailure.invalidResponse).key == "txt.common.failed")
        #expect(MapPresentation.readFailure(ClientFailure.offline).key == "txt.state.offline")
        #expect(Copy("txt.entry.count_format", "3").text == "3回目")
    }
}

// 見比べの直し⑥：横一列の重なりと地図への通知経路。
extension P30MapTests {
    @Test func presenceRowKeepsEachAdditionalFaceVisible() {
        #expect(MapPresenceLayout.width(count: 0) == 0)
        #expect(MapPresenceLayout.width(count: 1) == MapPresenceLayout.side)
        #expect(MapPresenceLayout.step > 0)
        #expect(MapPresenceLayout.step < MapPresenceLayout.side)
        #expect(MapPresenceLayout.width(count: 4) == MapPresenceLayout.side + 3 * MapPresenceLayout.step)
    }
    @Test func childSurfaceCanPublishReplaceAndClearMapToast() {
        var received: Copy?
        let action = MapToastAction { received = $0 }
        action(Copy("txt.pin.place_outside"))
        #expect(received?.key == "txt.pin.place_outside")
        action(Copy("txt.common.failed"))
        #expect(received?.key == "txt.common.failed")
        action(nil)
        #expect(received == nil)
    }
}


extension P30MapTests {
    @Test func repeatedLocateAtSamePointStillRequestsCameraMove() async {
        let screen = model()
        screen.street = .object(["area_version": .number(1), "area": .array(LocationAPI.vertices.map {
            .object(["lat": .number($0.latitude), "lon": .number($0.longitude)])
        })])
        await screen.locate(review: true)
        let first = screen.located
        let revision = screen.locateRevision
        #expect(first != nil)
        await screen.locate(review: true)
        #expect(screen.located == first)
        #expect(screen.locateRevision == revision + 1)
    }
    @Test func viewportWaitsForStreetAndNeverRefitsAfterRefresh() throws {
        var viewport = MapViewport()
        viewport.initialize(points: [])
        #expect(!viewport.initialized)
        let origin = MKMapRect.world.origin
        let points = [origin, MKMapPoint(x: origin.x + 1000, y: origin.y + 1000)]
        viewport.initialize(points: points)
        #expect(viewport.initialized)
        let initial = try #require(viewport.position.camera)
        #expect(initial.pitch == MapViewport.pitch)
        #expect(initial.distance >= MapViewport.minimumDistance)
        viewport.focus(initial.centerCoordinate, distance: MapViewport.locateDistance)
        let focused = viewport.position
        viewport.initialize(points: points.reversed())
        viewport.initialize(points: [])
        #expect(viewport.position == focused)
        #expect(viewport.position.camera?.distance == MapViewport.locateDistance)
        #expect(MapViewport.locateDistance < MapViewport.minimumDistance)
        #expect(viewport.position.camera?.pitch == MapViewport.pitch)
    }
    @Test func boundarySnapshotKeepsInputsUntilDistanceStepOrAreaChanges() {
        let origin = MKMapPoint(x: MKMapRect.world.midX, y: MKMapRect.world.midY)
        let vertices = [origin, MKMapPoint(x: origin.x + 1000, y: origin.y),
                        MKMapPoint(x: origin.x + 1000, y: origin.y + 1000)]
        var snapshot = MapBoundarySnapshot()
        let distance = MapObjectStyle.referenceDistance
        snapshot.update(vertices: vertices, distance: distance)
        let points = snapshot.points, scale = snapshot.scale
        snapshot.update(vertices: vertices, distance: distance * pow(MapBoundarySnapshot.distanceRatio, 0.25))
        #expect(snapshot.points.map(\.x) == points.map(\.x))
        #expect(snapshot.points.map(\.y) == points.map(\.y))
        #expect(snapshot.scale == scale)
        snapshot.update(vertices: vertices, distance: distance * MapBoundarySnapshot.distanceRatio)
        #expect(snapshot.points.map(\.x) != points.map(\.x))
        #expect(snapshot.scale < scale)
        snapshot.update(vertices: [], distance: distance * MapBoundarySnapshot.distanceRatio)
        #expect(snapshot.points.isEmpty)
        snapshot.update(vertices: vertices, distance: distance)
        #expect(snapshot.points.map(\.x) == points.map(\.x))
        #expect(snapshot.points.map(\.y) == points.map(\.y))
        #expect(snapshot.scale == scale)
    }
    @Test func groundBoundaryClosesAndRoundingShrinksWhenZoomingIn() {
        let center = MKMapPoint(x: MKMapRect.world.midX, y: MKMapRect.world.midY)
        let vertices = [center, MKMapPoint(x: center.x + 1000, y: center.y),
                        MKMapPoint(x: center.x + 1000, y: center.y + 1000), MKMapPoint(x: center.x, y: center.y + 1000)]
        let near = MapBoundaryStyle.points(vertices, distance: MapViewport.locateDistance)
        let far = MapBoundaryStyle.points(vertices, distance: MapObjectStyle.referenceDistance)
        #expect(near.first?.x == near.last?.x && near.first?.y == near.last?.y)
        #expect(far.first?.x == far.last?.x && far.first?.y == far.last?.y)
        func nearest(_ points: [MKMapPoint]) -> Double { points.map { hypot($0.x - center.x, $0.y - center.y) }.min()! }
        #expect(nearest(near) < nearest(far))
        #expect(MapBoundaryStyle.radius(distance: MapViewport.locateDistance) < MapBoundaryStyle.radius(distance: MapObjectStyle.referenceDistance))
        #expect(MapBoundaryStyle.points([], distance: 0).isEmpty)
        #expect(MapBoundaryStyle.outerWidth < StreetBoundaryStyle.outerWidth)
        #expect(MapBoundaryStyle.innerWidth < MapBoundaryStyle.outerWidth)
        #expect(MapObjectStyle.markerScale < 1)
    }
    @Test func mapRetainsNativeViewAcrossStateChanges() async throws {
        let screen = model()
        let host = UIHostingController(rootView: MapScreen(model: screen))
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = host; window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil }
        func map(in view: UIView) -> MKMapView? {
            if let value = view as? MKMapView { return value }
            return view.subviews.lazy.compactMap { map(in: $0) }.first
        }
        try await Task.sleep(for: .milliseconds(200))
        let original = try #require(map(in: host.view))
        for state in [VisitLocationState.observing, .ghost, .otherDevice, .notJoined] {
            screen.sampleState = state
            screen.notice = state == .ghost ? Copy("txt.state.offline") : nil
            screen.load = .ready(true)
            try await Task.sleep(for: .milliseconds(100))
            #expect(map(in: host.view) === original)
            #expect(original.traitCollection.userInterfaceStyle == .dark)
        }
    }
}


extension P30MapTests {
    @Test func photoRimsSampleBackdropInsteadOfPhoto() async throws {
        let source = UIGraphicsImageRenderer(size: CGSize(width: 80, height: 80)).image { context in
            UIColor.green.setFill(); context.fill(CGRect(x: 0, y: 0, width: 80, height: 80))
        }
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: AnyView(Color.clear))
        window.rootViewController = host; window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil }
        for presence in [true, false] {
            func content(_ color: Color) -> AnyView {
                AnyView(ZStack {
                    color
                    if presence { PresenceIcon(image: Image(uiImage: source), side: PresenceStackGeometry.side) }
                    else { MarkerPhoto(photo: Image(uiImage: source)) }
                }.ignoresSafeArea().environment(\.colorScheme, .dark))
            }
            var samples: [[UInt8]] = []
            for color in [Color.red, Color.blue] {
                host.rootView = content(color)
                try await Task.sleep(for: .milliseconds(150))
                window.layoutIfNeeded()
                let format = UIGraphicsImageRendererFormat(); format.scale = 1
                let rendered = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
                    window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
                }
                let cg = try #require(rendered.cgImage)
                var pixels = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
                let context = try #require(CGContext(data: &pixels, width: cg.width, height: cg.height, bitsPerComponent: 8,
                    bytesPerRow: cg.width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                context.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
                let radius = (presence ? PresenceStackGeometry.side : MarkerPhoto.outer) / 2
                let index = ((cg.height / 2 - Int(radius) + 3) * cg.width + cg.width / 2) * 4
                samples.append(Array(pixels[index..<(index + 3)]))
            }
            // 同じ緑の写真でも、縁は背後の赤／青に追従する。写真自身をぼかす旧実装では一致する。
            #expect(Int(samples[0][0]) > Int(samples[1][0]) + 20)
            #expect(Int(samples[1][2]) > Int(samples[0][2]) + 20)
        }
    }
}
