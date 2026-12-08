import Foundation
import Testing
import UIKit
import CoreImage
import ImageIO
import SwiftUI
@testable import DigitalExit

@MainActor struct P34SettingsTests {
    func model(api: @escaping (String, [String: JSONValue]) async throws -> JSONValue = { _, _ in .object([:]) }, offline: @escaping () -> Bool = { false }, submit: @escaping ([String: JSONValue]) async throws -> JSONValue = { _ in .null }, upload: @escaping (Data, Bool) async throws -> Void = { _, _ in }, logout: @escaping () async throws -> Void = {}) -> SettingsPresentation {
        SettingsPresentation(offline: offline, api: api, submit: submit, upload: upload, logout: logout)
    }
    func list(state: String = "usable", code: String? = nil) -> JSONValue {
        .object(["current": code.map { .object(["id": .string("row"), "code": .string($0), "expires_at": .string("2099-01-01T00:00:00.000Z")]) } ?? .null,
            "remaining": .number(3), "weekly_limit": .number(17), "paused": .bool(false),
            "history": .array([.object(["id": .string("row"), "state": .string(state), "created_at": .string("2026-12-01T00:00:00.000Z"), "recipient": .null])])])
    }
    @Test func readFailureRetainsEveryScreen() async {
        for screen in [SettingsPresentation.Screen.settings, .profile_edit, .street_icon, .invite] {
            var fail = true
            let m = model(api: { _, _ in if fail { throw ClientFailure.offline }; return self.list() })
            m.open(screen); #expect(m.load.stateKey == "st.loading")
            await m.refresh(); #expect(m.load.stateKey == "st.error")
            fail = false; await m.refresh(); #expect(m.load.stateKey == "st.ready")
            fail = true; await m.refresh(); #expect(m.load.stateKey == "st.offline"); #expect(m.load.value == list())
            fail = false; await m.refresh(); #expect(m.load.stateKey == "st.ready")
        }
    }
    @Test func loadingDoesNotIssueInvite() async {
        var writes = 0
        let m = model(api: { _, _ in self.list() }, submit: { _ in writes += 1; return .null })
        m.open(.invite); await m.refresh(); #expect(writes == 0); #expect(m.current == nil)
    }
    @Test func logoutAndRevokeCancelMakeNoCalls() async {
        var calls = 0
        let m = model(api: { _, _ in calls += 1; return .null }, logout: { calls += 1 })
        m.confirmingLogout = true; m.cancelLogout(); await m.confirmLogout()
        m.revokeID = "row"; m.cancelRevoke(); await m.confirmRevoke()
        #expect(calls == 0)
    }
    @Test func logoutConfirmationUsesExistingAction() async {
        var calls = 0; let m = model(logout: { calls += 1 })
        m.confirmingLogout = true; await m.confirmLogout(); #expect(calls == 1)
    }
    @Test func allWritesOfflineNoAutomaticRetry() async {
        var calls = 0, disconnected = true
        let m = model(api: { _, _ in calls += 1; return .null }, offline: { disconnected }, submit: { _ in calls += 1; return .null }, upload: { _, _ in calls += 1 }, logout: { calls += 1 })
        m.name = "sample"; await m.saveProfile(); #expect(m.message?.key == "txt.common.offline_write")
        await m.replaceIcon(Data()); await m.issue(); m.revokeID = "row"; await m.confirmRevoke()
        m.confirmingLogout = true; await m.confirmLogout(); #expect(calls == 0)
        disconnected = false; await Task.yield(); #expect(calls == 0)
    }
    @Test(arguments: ["name_taken", "invalid_input", "content_blocked"])
    func nameErrorsKeepDraft(_ word: String) async {
        let m = model(api: { _, _ in throw APIError(word) }); m.open(.profile_edit); m.name = "sample"
        await m.saveProfile(); #expect(m.name == "sample")
        #expect(m.message?.key == (word == "name_taken" ? "txt.profile.name_taken" : word == "invalid_input" ? "txt.profile.name_invalid" : "txt.err.content_blocked"))
    }
    @Test func profileWaitsForAllSaves() async {
        var calls: [String] = []
        let m = model(api: { op, _ in calls.append(op); return .object(["name": .string("sample")]) }, upload: { _, avatar in calls.append(avatar ? "avatar" : "icon") })
        m.open(.profile_edit); m.name = "sample"; m.photo = Data([1])
        await m.saveProfile(); #expect(calls == ["profile_save", "avatar", "profile_get"]); #expect(m.result == "saved")
    }
    @Test func failedUploadRetainsPhotoAndNeverSaved() async {
        let m = model(upload: { _, _ in throw APIError("version_conflict") }); m.open(.profile_edit); m.name = "sample"; m.photo = Data([1])
        await m.saveProfile(); #expect(m.result == "upload_failed"); #expect(m.photo != nil)
    }
    @Test func backDiscardsDraftWithoutSavingAndInviteReturnsOrigin() {
        let m = model(); m.open(.profile_edit); m.name = "draft"; m.photo = Data([1]); #expect(m.back() == .settings); #expect(m.photo == nil)
        m.open(.invite, from: .home); #expect(m.back() == .home)
        m.open(.invite); #expect(m.back() == .settings)
    }
    @Test func pickerCancelRetainsDraft() async {
        let m = model(); m.open(.profile_edit); m.photo = Data([1]); await m.selectedPhoto(nil); #expect(m.photo == Data([1]))
    }
    @Test(arguments: ["invalid_input", "not_found"])
    func iconServerFailureUsesUploadCopy(_ word: String) async {
        let m = model(upload: { _, _ in throw APIError(word) }); m.open(.street_icon); await m.replaceIcon(Data())
        #expect(m.result == "failed"); #expect(m.message?.key == "txt.profile.upload_failed")
    }
    @Test func iconSuccessReloadsBothPaths() async {
        let expected: JSONValue = .object(["today_path": .null, "contribution_path": .string("new")])
        var uploadAvatar = true
        let m = model(api: { _, _ in expected }, upload: { _, avatar in uploadAvatar = avatar }); m.open(.street_icon); await m.replaceIcon(Data())
        #expect(!uploadAvatar); #expect(m.icon.value == expected)
    }
    @Test(arguments: ["invite_limit", "invite_paused"])
    func inviteErrorsUseServerLimit(_ word: String) async {
        let m = model(submit: { _ in throw APIError(word) }); m.open(.invite); m.invites = .ready(list())
        await m.issue(); #expect(m.result == (word == "invite_limit" ? "limit" : "paused"))
        if word == "invite_limit" { #expect(m.message?.arguments == [String(InviteRules.windowDays), "17"]) }
    }
    @Test(arguments: ["usable", "expired", "used", "revoked"])
    func historyActionsAndWords(_ state: String) async {
        var bodies: [[String: JSONValue]] = []
        let m = model(api: { _, _ in self.list(state: state) }, submit: { body in bodies.append(body); return .null }); m.open(.invite); await m.refresh()
        let row = list(state: state)["history"].list[0]; await m.issue(id: "row"); if !m.history.isEmpty { m.askRevoke(row) }
        let allowed = state == "usable"
        #expect(bodies.count == (allowed ? 1 : 0)); #expect((m.revokeID != nil) == allowed)
        #expect(SettingsPresentation.stateCopy(state).key == "txt.invite.state_" + state)
    }
    @Test func revokeInvalidResponseIsVisible() async {
        let m = model(api: { _, _ in throw APIError("invalid_input") }); m.open(.invite); m.revokeID = "row"; await m.confirmRevoke(); #expect(m.message != nil)
    }
    @Test func expiryRemovesQRAtBoundary() {
        let m = model(); let code = String(repeating: "A", count: OnboardingRules.inviteLength); m.invites = .ready(list(code: code))
        let expiry = ServerClock.date(.string("2099-01-01T00:00:00.000Z"))!
        m.now = expiry.addingTimeInterval(-1); #expect(m.current != nil); m.now = expiry; #expect(m.current == nil)
    }
    @Test func datesAreCanonical() { #expect(SettingsPresentation.date(.string("2026-12-01T00:00:00.000Z")) == "2026-12-01") }
    @Test func inviteHistoryRecipientNameIsVisibleOnWhiteRow() throws {
        let screen = SettingsScreens(model: model(), back: {}, bottomBar: AnyView(EmptyView()))
        func darkPixels(name: String) throws -> Int {
            let row: JSONValue = .object(["created_at": .string("2026-12-01T00:00:00.000Z"), "state": .string("used"),
                "recipient": .object(["name": .string(name), "withdrawn": .bool(false)])])
            // 比較画面と同じ393 pt、左右25 ptの余白。読み上げだけでなく実際の文字の描画を確認する。
            let renderer = ImageRenderer(content: screen.historyRow(row).frame(width: 393 - 25 * 2).environment(\.colorScheme, .light))
            renderer.scale = 3
            let image = try #require(renderer.cgImage)
            var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
            let context = try #require(CGContext(data: &pixels, width: image.width, height: image.height,
                bitsPerComponent: 8, bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return stride(from: 0, to: pixels.count, by: 4).filter {
                pixels[$0] < 100 && pixels[$0 + 1] < 100 && pixels[$0 + 2] < 100 && pixels[$0 + 3] > 200
            }.count
        }
        #expect(PersonChip(photo: Image(uiImage: UIImage()), name: "sample", onSelect: {}).label == "@sample")
        #expect(try darkPixels(name: "sample") > darkPixels(name: ""))
    }
    @Test func qrRejectsOtherShapes() {
        for code in ["", "abc", String(repeating: "a", count: OnboardingRules.inviteLength)] { #expect(throws: APIError.self) { try InviteQR.modules(code) } }
    }
    @Test func qrShapeAndHeaderAndIndependentReference() throws {
        let code = String(repeating: "A", count: OnboardingRules.inviteLength)
        let words = try InviteQR.dataWords(code)
        #expect(words.count == InviteQR.dataCount); #expect(words[0] >> 4 == InviteQR.mode)
        #expect(((words[0]&15)<<5 | words[1]>>3) == OnboardingRules.inviteLength)
        let matrix = try InviteQR.modules(code); #expect(matrix.count == InviteQR.size); #expect(InviteQR.version == 2); #expect(InviteQR.correction == "H")
        // 独立した Project Nayuki の Version 2/H/Alphanumeric/mask 0 と全マスを照合。
        #expect(matrix.map { $0.map { $0 ? "1" : "0" }.joined() }.joined(separator: "\n") == Self.reference)
    }
    @Test func manualRetryUsesSameCoreReceipt() async throws {
        let time = TestTime(); let api = FakeStreet(time: time); let state = ConnectionState(); let clock = ServerClock(source: time.source)
        let store = try IntentStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), endpoint: URL(string: "https://example.invalid")!, sessionID: UUID())
        defer { Task { try? await store.erase() } }
        try await clock.synchronize(using: api, connection: state)
        let command = CommandClient(api: api, intent: store, connection: state, clock: clock)
        let m = model(submit: { try await command.submit(kind: .inviteCreate, body: $0) }); m.open(.invite)
        await api.settings(fail: true); await m.issue(); await m.issue()
        let sent = await api.calls.filter { $0.0 == "command_execute" }
        #expect(sent.count == 2); #expect(sent[0].1["id"] == sent[1].1["id"])
        #expect(await api.calls.filter { $0.0 == "command_prepare" }.count == 1)
    }
    @Test func selectedPhotosStripGPSBeforeEitherUpload() async throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: DeviceRules.imageMaxSide * 2, height: DeviceRules.imageMaxSide)).image { c in UIColor.red.setFill(); c.fill(CGRect(x: 0, y: 0, width: DeviceRules.imageMaxSide * 2, height: DeviceRules.imageMaxSide)) }
        let original = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(original, "public.jpeg" as CFString, 1, nil))
        // 位置の値を持たないGPSメタデータでも、辞書全体が除去されることを確認。
        CGImageDestinationAddImage(destination, try #require(image.cgImage), [kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSVersion: [2,3,0,0]]] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        var uploaded: [Data] = []
        let m = model(upload: { data, _ in uploaded.append(data) })
        m.open(.profile_edit); m.name = "sample"; await m.selectedPhoto(.success(original as Data)); #expect(uploaded.isEmpty)
        await m.saveProfile(); m.open(.street_icon); await m.selectedPhoto(.success(original as Data)); #expect(uploaded.count == 2)
        for data in uploaded {
            let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
            let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
            #expect(properties[kCGImagePropertyGPSDictionary] == nil)
            #expect(properties[kCGImagePropertyPixelWidth] as? Int == DeviceRules.imageMaxSide)
            #expect(properties[kCGImagePropertyPixelHeight] as? Int == DeviceRules.imageMaxSide)
            #expect(CGImageSourceGetType(source) == "public.jpeg" as CFString)
            #expect(data.count <= DeviceRules.imageMaxBytes)
        }
    }
    @Test func failedInviteHidesPreviouslyLoadedContent() throws {
        let empty = model(); empty.open(.invite); empty.invites.failed()
        let stale = model(); stale.open(.invite)
        stale.invites = .ready(list(code: String(repeating: "A", count: OnboardingRules.inviteLength)))
        stale.invites.failed()
        func render(_ value: SettingsPresentation) throws -> Data {
            let renderer = ImageRenderer(content: SettingsScreens(model: value, back: {}, bottomBar: AnyView(EmptyView())).page.frame(width: 393, height: 852))
            return try #require(renderer.uiImage?.pngData())
        }
        #expect(empty.qrUnavailable && stale.qrUnavailable)
        #expect(try render(empty) == render(stale))
    }
    @Test func connectedQRContourRoundsBothKindsOfCorner() {
        let path = InviteQR.contour([[true, true], [true, false]], unit: 10)
        #expect(path.contains(CGPoint(x: 10, y: 5))) // 隣り合うマスに継ぎ目がない
        #expect(!path.contains(CGPoint(x: 0.1, y: 0.1))) // 凸角を丸める
        #expect(path.contains(CGPoint(x: 10.1, y: 10.1))) // 凹角も埋めて丸める
        #expect(!path.contains(CGPoint(x: 16, y: 16)))
        let ring = InviteQR.contour([[true, true, true], [true, false, true], [true, true, true]], unit: 10)
        #expect(!ring.contains(CGPoint(x: 15, y: 15), eoFill: true))
        #expect(ring.contains(CGPoint(x: 10.1, y: 10.1), eoFill: true))
    }
    @Test func expiryGaugeFadesGraduallyAndFitsQRWidth() {
        let values = (0..<InviteQR.expiryTicks).map { InviteQR.tickOpacity($0, fraction: 0.8) }
        #expect(zip(values, values.dropFirst()).allSatisfy { $0 >= $1 })
        #expect(Set(values).count > 5)
        #expect(InviteQR.tickOpacity(0, fraction: 0) == 0.12)
        #expect(InviteQR.tickOpacity(0, fraction: 1) == 1)
        let renderer = ImageRenderer(content: InviteExpiryBar(fraction: 0.8))
        #expect(renderer.uiImage?.size == CGSize(width: InviteQR.displaySide, height: InviteQR.gaugeHeight))
    }
    @Test(arguments: 0..<8) func renderedQRWithLogoIsReadable(_ seed: Int) throws {
        let alphabet = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        let code = seed == 0 ? String(repeating: "A", count: OnboardingRules.inviteLength) : String((0..<OnboardingRules.inviteLength).map { alphabet[($0 * 13 + seed * 7) % alphabet.count] })
        let renderer = ImageRenderer(content: InviteQRView(code: code).padding(30).background(.white)); renderer.scale = 3
        let image = try #require(renderer.cgImage)
        let context = CIContext(options: [.useSoftwareRenderer: true])
        let detector = try #require(CIDetector(ofType: CIDetectorTypeQRCode, context: context, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]))
        let found = detector.features(in: CIImage(cgImage: image)).compactMap { ($0 as? CIQRCodeFeature)?.messageString }
        #expect(found.contains(code))
    }
    @Test func successfulReissueNeverRestoresOldQROnReadFailure() async {
        let code = String(repeating: "B", count: OnboardingRules.inviteLength)
        let replacement: JSONValue = .object(["id": .string("row"), "code": .string(code), "expires_at": .string("2099-01-01T00:00:00.000Z")])
        let m = model(api: { _, _ in throw ClientFailure.offline }, submit: { _ in replacement })
        m.open(.invite); m.invites = .ready(list(code: String(repeating: "A", count: OnboardingRules.inviteLength)))
        await m.issue(id: "row"); #expect(m.current == replacement); #expect(m.invites.stateKey == "st.offline")
    }
    @Test func revokeSuccessRemovesQRBeforeReload() async {
        let m = model(api: { operation, _ in if operation == "invite_list" { throw ClientFailure.offline }; return .object(["revoked": .bool(true)]) })
        m.open(.invite); m.invites = .ready(list(code: String(repeating: "A", count: OnboardingRules.inviteLength)))
        m.revokeID = "row"; await m.confirmRevoke(); #expect(m.current == nil); #expect(m.history.isEmpty)
    }
    @Test func emptyHistoryRetainsIssueAndShowsEmptyState() async {
        let value: JSONValue = .object(["current": .null, "history": .array([]), "remaining": .number(3)])
        let m = model(api: { _, _ in value }); m.open(.invite); await m.refresh()
        #expect(m.load.stateKey == "st.empty"); #expect(m.invites.value == value)
    }
    @Test func concurrentSaveIsSuppressed() async {
        var calls = 0
        var release: CheckedContinuation<Void, Never>?
        let m = model(api: { operation, _ in
            calls += 1
            if operation == "profile_save" { await withCheckedContinuation { release = $0 } }
            return .object([:])
        }); m.open(.profile_edit); m.name = "sample"
        let first = Task { await m.saveProfile() }
        while release == nil { await Task.yield() }
        await m.saveProfile()
        release?.resume(); await first.value
        #expect(calls == 2)
    }
    @Test func historyNewestFirstAndServerRemaining() async {
        let old: JSONValue = .object(["id": .string("old"), "state": .string("used"), "created_at": .string("2026-12-01T00:00:00.000Z")])
        let new: JSONValue = .object(["id": .string("new"), "state": .string("usable"), "created_at": .string("2026-12-02T00:00:00.000Z")])
        let m = model(api: { _, _ in .object(["history": .array([old, new]), "remaining": .number(29), "weekly_limit": .number(100)]) })
        m.open(.invite); await m.refresh(); #expect(m.history == [new, old]); #expect(m.invites.value?["remaining"] == .number(29))
    }
    @Test func shuffleRefreshesTodayAndContributionAtServerBoundary() async {
        let boundary = ServerClock.date(.string("2026-12-05T00:00:00.000Z"))!
        var calls = 0
        let m = model(api: { _, _ in calls += 1; return .object(["today_path": .string("updated"), "contribution_path": .string("mine")]) })
        m.open(.street_icon); m.now = boundary.addingTimeInterval(-1)
        m.icon = .ready(.object(["next_shuffle_at": .string("2026-12-05T00:00:00.000Z")]))
        await m.tick(boundary); await m.tick(boundary.addingTimeInterval(1))
        #expect(calls == 1); #expect(m.icon.value?["today_path"] == .string("updated")); #expect(m.icon.value?["contribution_path"] == .string("mine"))
    }
    @Test func refreshedPolicyClearsPausedState() async {
        let m = model(api: { _, _ in self.list() }); m.open(.invite); m.result = "paused"
        await m.refresh(); #expect(!m.paused)
    }
    @Test func limitDisablesBothIssueAndReissueUntilRefresh() async {
        var writes = 0
        let m = model(api: { _, _ in self.list() }, submit: { _ in writes += 1; return .null })
        m.open(.invite); m.invites = .ready(list()); m.result = "limit"
        #expect(m.issueDisabled)
        await m.issue(); await m.issue(id: "row"); #expect(writes == 0)
        await m.refresh(); #expect(!m.issueDisabled)
        await m.issue(id: "row"); #expect(writes == 1)
        m.invites = .ready(.object(["remaining": .number(0)]))
        #expect(m.limited); await m.issue(); #expect(writes == 1)
    }
    @Test func historyOnlyIncludesUnusedAndRegistered() {
        let m = model()
        m.invites = .ready(.object(["history": .array(["usable", "used", "expired", "revoked"].map { .object(["state": .string($0)]) })]))
        #expect(Set(m.history.compactMap { $0["state"].string }) == Set(["usable", "used"]))
    }
    @Test func swipeDeleteRequiresConfirmationAndRemovesRow() async {
        var writes = 0
        let m = model(api: { operation, _ in
            if operation == "invite_revoke" { writes += 1; return .null }
            throw ClientFailure.offline
        })
        m.open(.invite); m.invites = .ready(list())
        m.askRevoke(m.history[0]); #expect(writes == 0)
        m.cancelRevoke(); await m.confirmRevoke(); #expect(writes == 0)
        m.askRevoke(m.history[0]); await m.confirmRevoke()
        #expect(writes == 1); #expect(m.history.isEmpty)
    }
    @Test func expiryBarUsesCurrentHistoryLifetime() {
        let m = model()
        let start = ServerClock.date(.string("2026-12-01T00:00:00.000Z"))!
        let end = start.addingTimeInterval(100)
        m.invites = .ready(.object([
            "current": .object(["id": .string("row"), "expires_at": .string("2026-12-01T00:01:40.000Z")]),
            "history": list()["history"]
        ]))
        m.now = start; #expect(m.expiryFraction == 1)
        m.now = start.addingTimeInterval(50); #expect(m.expiryFraction == 0.5)
        m.now = end; #expect(m.expiryFraction == 0)
        m.invites.failed(); #expect(m.qrUnavailable)
    }
    static let reference = """
1111111011110101101111111
1000001000010110101000001
1011101000011010001011101
1011101010111100101011101
1011101000001011101011101
1000001000111100001000001
1111111010101010101111111
0000000000011100100000000
0010111010111110110001001
0111100000010110101101100
0000001111100110001100100
1011010111001110110000001
1100101000000010010011001
0011110001100011011111010
1011001010101100011111010
0110110000000101011111010
1011011000001010111110110
0000000010000011100010100
1111111000010010101010001
1000001010010000100010010
1011101010010101111110000
1011101000010111110011010
1011101011001001001011101
1000001001111001010100111
1111111000001110101100101
"""
}

@MainActor struct R19ImageVersionTests {
    let old = "2026-12-04T10:00:00.123456+09:00"
    let new = "2026-12-04T10:01:00.123456+09:00"
    func person(_ version: String) -> JSONValue {
        .object(["id": .string("sample"), "name": .string("sample"), "avatar_path": .string("sample/photo.jpg"), "avatar_version": .string(version)])
    }
    func jpeg(_ color: UIColor) -> Data {
        UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image { context in
            color.setFill(); context.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
        }.jpegData(compressionQuality: 1)!
    }
    @Test func twoPhotoSavesDisplayNewImageBytes() async throws {
        var version = old
        var bytes = jpeg(.white)
        var uploads: [Data] = []
        let m = P34SettingsTests().model(api: { _, _ in .object([
            "name": .string("sample"), "avatar_path": .string("sample/photo.jpg"),
            "avatar_version": .string(version)]) }, upload: { data, avatar in
                #expect(avatar)
                uploads.append(data); bytes = data; version = String(uploads.count)
            })
        m.fetchImage = { _ in bytes }
        m.open(.profile_edit); await m.refresh()
        for color in [UIColor.red, UIColor.blue] {
            await m.selectedPhoto(.success(jpeg(color)))
            let selected = try #require(m.photo)
            await m.saveProfile()
            let key = try #require(m.profile.value?.storageImage())
            let displayed = try #require(m.images[key])
            #expect(key.version == String(uploads.count))
            #expect(displayed.pngData() == UIImage(data: selected)?.pngData())
            #expect(m.result == "saved")
        }
        #expect(uploads.count == 2 && uploads[0] != uploads[1])
    }
    @Test func authenticatedURLIncludesExactVersion() throws {
        for bucket in ["avatars", "street-icons"] {
            let a = StorageImage(bucket: bucket, path: "sample/photo.jpg", version: old)
            let b = StorageImage(bucket: bucket, path: a.path, version: new)
            let base = try #require(URL(string: "https://example.invalid"))
            let url = a.url(base: base)
            #expect(url.path == "/storage/v1/object/authenticated/\(bucket)/sample/photo.jpg")
            #expect(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems == [URLQueryItem(name: "v", value: old)])
            #expect(url.absoluteString.contains("%2B09:00"))
            #expect(url != b.url(base: base))
        }
    }
    @Test func profileSaveImmediatelyLoadsNewVersion() async throws {
        var version = old
        var fetched: [StorageImage] = []
        let m = P34SettingsTests().model(api: { _, _ in self.person(version) }, upload: { _, _ in version = self.new })
        m.fetchImage = { image in fetched.append(image); return self.jpeg(image.version == self.old ? .red : .blue) }
        m.open(.profile_edit); await m.refresh(); await m.refresh()
        let first = try #require(m.images[person(old).storageImage()!])
        #expect(fetched.count == 1)
        m.photo = jpeg(.blue); await m.saveProfile()
        let current = try #require(m.profile.value?.storageImage())
        #expect(current.version == new)
        #expect(m.images[current] != nil && m.images[current] !== first)
        #expect(fetched.map(\.version) == [old, new])
        #expect(m.photo == nil && m.result == "saved")
        m.open(.settings); await m.refresh()
        #expect(m.profile.value?.storageImage() == current && fetched.count == 2)
    }
    @Test func streetIconsReloadBothVersions() async throws {
        var version = old
        let m = P34SettingsTests().model(api: { _, _ in .object([
            "today_path": .string("sample/today.jpg"), "today_version": .string(version),
            "contribution_path": .string("sample/mine.jpg"), "contribution_version": .string(version)]) })
        var fetched: [StorageImage] = []
        m.fetchImage = { image in fetched.append(image); return self.jpeg(.red) }
        m.open(.street_icon); await m.refresh(); await m.refresh()
        #expect(fetched.count == 2)
        version = new; await m.refresh()
        #expect(fetched.count == 4)
        #expect(fetched.allSatisfy { $0.bucket == "street-icons" })
        for prefix in ["today", "contribution"] {
            let key = try #require(m.icon.value?.storageImage(prefix, bucket: "street-icons"))
            #expect(key.version == new && m.images[key] != nil)
        }
    }
    @Test func chatRefreshReloadsSamePathWithNewVersion() async throws {
        let f = ChatFixture(); var fetched: [StorageImage] = []
        func row(_ version: String) -> JSONValue { .object(["id": .string("post"), "kind": .string("post"), "created_at": f.date(0), "author": person(version)]) }
        f.rows = [row(old)]
        f.model.fetchImage = { image in fetched.append(image); return self.jpeg(.red) }
        await f.model.show(); await f.model.refresh(force: true)
        #expect(fetched.count == 1)
        f.rows = [row(new)]; await f.model.refresh(force: true)
        #expect(fetched.map(\.version) == [old, new])
        #expect(f.model.images[person(new).storageImage()!] != nil)
        #expect(f.model.images[person(old).storageImage()!] == nil)
    }
    @MainActor final class VersionState { var value: String; init(_ value: String) { self.value = value } }
    @Test func inboxRefreshReloadsActorVersion() async {
        let version = VersionState(old)
        var fetched: [StorageImage] = []
        let signals = SignalState()
        signals.fetchNotifications = { .object(["items": .array([.object(["id": .string("notice"), "actor": self.person(version.value)])])]) }
        let m = InboxPresentation(signals: signals, api: { _, _ in .null })
        m.fetchImage = { image in fetched.append(image); return self.jpeg(.red) }
        await m.refresh(); await m.refresh(); #expect(fetched.count == 1)
        version.value = new; await m.refresh()
        #expect(fetched.map(\.version) == [old, new])
        #expect(m.images[person(new).storageImage()!] != nil)
    }

    @Test func pinReloadsHostVersion() async {
        let m = PinPresentation(api: { _, _ in .null }, submit: { _, _ in .null })
        var fetched: [StorageImage] = []
        m.fetchImage = { image in fetched.append(image); return self.jpeg(.red) }
        m.draftHost = person(old); await m.loadImages(); await m.loadImages()
        #expect(fetched.count == 1)
        m.draftHost = person(new); await m.loadImages()
        #expect(fetched.map(\.version) == [old, new])
        #expect(m.images[person(new).storageImage()!] != nil)
    }
    @Test func blocksReloadPersonVersion() async {
        var version = old, fetched: [StorageImage] = []
        let m = SafetyPresentation(offline: { false }, api: { _, _ in .object(["people": .array([self.person(version)])]) })
        m.fetchImage = { image in fetched.append(image); return self.jpeg(.red) }
        await m.refreshBlocks(); await m.refreshBlocks(); #expect(fetched.count == 1)
        version = new; await m.refreshBlocks()
        #expect(fetched.map(\.version) == [old, new])
        #expect(m.images[person(new).storageImage()!] != nil)
    }
    @Test func reportEvidenceReloadsVersionAndSeparatesBuckets() async {
        var version = old, bucket = "avatars", fetched: [StorageImage] = []
        let m = OperatorPresentation(allowed: { true }, offline: { false }, api: { _, _ in
            .object(["evidence": .object(["path": .string("sample/photo.jpg"), "version": .string(version), "bucket": .string(bucket)])])
        }, submit: { _ in .null }, writer: { nil })
        m.fetchImage = { image in fetched.append(image); return self.jpeg(.red) }
        m.open(.op_report); await m.refresh(); await m.refresh(); #expect(fetched.count == 1)
        version = new; await m.refresh()
        bucket = "street-icons"; await m.refresh()
        #expect(fetched.map(\.version) == [old, new, new])
        #expect(fetched.map(\.bucket) == ["avatars", "avatars", "street-icons"])
        #expect(m.images[m.selected["evidence"].storageImage("", bucket: bucket)!] != nil)
    }

    @Test func mapReloadsIconAndAvatarVersions() async {
        let m = P30MapTests().model(); m.visible = true
        var fetched: [StorageImage] = []
        m.fetchImage = { image in fetched.append(image); return self.jpeg(.red) }
        func update(_ version: String) {
            m.presence = .object(["groups": .array([.object(["members": .array([.object([
                "icon_path": .string("sample/icon.jpg"), "icon_version": .string(version), "expires_at": .string("2099-01-01T00:00:00.000Z")])])])])])
            m.pins = .object(["pins": .array([.object(["host": person(version), "expires_at": .string("2099-01-01T00:00:00.000Z")])])])
        }
        update(old); await m.loadImages(); await m.loadImages(); #expect(fetched.count == 2)
        update(new); await m.loadImages()
        #expect(fetched.count == 4)
        #expect(fetched.filter { $0.version == new }.count == 2)
        #expect(m.images.count == 2 && m.images.keys.allSatisfy { $0.version == new })
    }
}
