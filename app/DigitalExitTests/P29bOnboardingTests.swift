import Testing
import UIKit
import ImageIO
@testable import DigitalExit

@MainActor struct P29bOnboardingTests {
    @Test func consentConditions() {
        for age in ["under13", "13_17", "18_plus"] {
            for guardian in [false, true] {
                for agreed in [false, true] {
                    #expect(OnboardingPresentation.canConsent(age: age, guardian: guardian, agreed: agreed) ==
                            (agreed && (age == "18_plus" || (age == "13_17" && guardian))))
                }
            }
        }
    }
    @Test func photoCropSizeJPEGAndGPSRemoval() throws {
        let side = DeviceRules.imageMaxSide
        let size = CGSize(width: side * 2, height: side)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let source = UIGraphicsImageRenderer(size: size, format: format).image { c in
            UIColor.red.setFill(); c.fill(CGRect(origin: .zero, size: size))
            UIColor.green.setFill(); c.fill(CGRect(x: side / 2, y: 0, width: side, height: side))
        }
        let original = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(original, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try #require(source.cgImage),
            [kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 35, kCGImagePropertyGPSLongitude: 139]] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        let jpeg = try OnboardingPhoto.jpeg(original as Data)
        #expect(jpeg.count > 0 && jpeg.count <= DeviceRules.imageMaxBytes)
        let decoded = try #require(CGImageSourceCreateWithData(jpeg as CFData, nil))
        #expect(CGImageSourceGetType(decoded) == "public.jpeg" as CFString)
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(decoded, 0, nil) as? [CFString: Any])
        #expect(properties[kCGImagePropertyPixelWidth] as? Int == side)
        #expect(properties[kCGImagePropertyPixelHeight] as? Int == side)
        #expect(properties[kCGImagePropertyGPSDictionary] == nil)
        // 中央の緑だけが切り出される。端の赤を含まない。
        let image = try #require(CGImageSourceCreateImageAtIndex(decoded, 0, nil))
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = try #require(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        #expect(pixel[1] > pixel[0])
    }
    @Test func invalidPhotoRejected() {
        #expect(throws: APIError("invalid_input")) { try OnboardingPhoto.jpeg(Data()) }
    }
}

@MainActor private final class OnboardingFixture {
    let auth: AuthSession
    let server: AccountServer
    let router: AccountRouter
    let connection = ConnectionState()
    var calls: [(String, [String: JSONValue])] = []
    var failure: APIError?
    var readFailure = false
    var clearCount = 0
    var logoutCount = 0
    var uploads: [(Data, Bool)] = []
    var next: JSONValue?
    var consentWait: CheckedContinuation<Void, Never>?
    var holdConsent = false
    lazy var model = makeModel()
    private func makeModel() -> OnboardingPresentation {
        OnboardingPresentation(router: router, connection: connection,
        api: { [unowned self] operation, payload in
            calls.append((operation, payload))
            if operation == "consent_accept", holdConsent {
                await withCheckedContinuation { consentWait = $0 }
            }
            if readFailure { throw ClientFailure.offline }
            if let failure, operation != "policy_get" { throw failure }
            if let next { await server.set(next) }
            switch operation {
            case "policy_get": return .object(["version": .string("new"), "terms_url": .string("https://example.invalid/terms"), "privacy_url": .string("https://example.invalid/privacy")])
            case "withdraw_prepare": return .object(["ticket": .string("synthetic-ticket")])
            case "profile_get": return .object(["name": .string("synthetic")])
            default: return .object(["accepted": .bool(true)])
            }
        }, upload: { [unowned self] data, avatar in
            if let failure { throw failure }
            uploads.append((data, avatar))
            if let next { await server.set(next) }; await router.refresh()
        }, clear: { [unowned self] in clearCount += 1; try await auth.clear(); await router.refresh() },
        logout: { [unowned self] in logoutCount += 1 })
    }
    init(status: String = "unregistered", consented: Bool = false, missing: [String] = []) async throws {
        auth = try await P20AccountTests().auth()
        server = AccountServer(P20AccountTests.value(status, consented: consented, missing: missing))
        let server = self.server
        router = AccountRouter(auth: auth, connection: connection, makeAPI: { _ in server })
        await router.start()
    }
    func consentReady() async {
        await model.loadPolicy(); model.age = "18_plus"; model.agreed = true
    }
}

extension P29bOnboardingTests {
    @Test func under13NeverSends() async throws {
        let f = try await OnboardingFixture(); await f.consentReady(); f.model.age = "under13"
        await f.model.acceptConsent()
        #expect(!f.model.canConsent && f.calls.map(\.0) == ["policy_get"])
        #expect(f.router.destination == .consent)
    }
    @Test func teenagerRequiresGuardianAndAgreement() async throws {
        let f = try await OnboardingFixture(); await f.consentReady(); f.model.age = "13_17"
        await f.model.acceptConsent(); #expect(f.calls.count == 1)
        f.model.guardian = true; f.model.agreed = false; await f.model.acceptConsent(); #expect(f.calls.count == 1)
        f.model.agreed = true; await f.model.acceptConsent()
        #expect(f.calls.last?.1["guardian_declared"] == .bool(true))
    }
    @Test func consentThenInviteThenSetupInOrder() async throws {
        let f = try await OnboardingFixture(); await f.consentReady()
        f.next = P20AccountTests.value("unregistered", consented: true)
        await f.model.acceptConsent(); #expect(f.router.destination == .invite_scan)
        f.next = P20AccountTests.value("setup_required", missing: ["name", "avatar", "street_icon"])
        await f.model.scan(String(repeating: "A", count: OnboardingRules.inviteLength))
        #expect(f.model.inviteState == .accepted && f.router.destination == .setup_name)
        f.model.name = "synthetic"
        f.next = P20AccountTests.value("setup_required", missing: ["avatar", "street_icon"])
        await f.model.saveName(); #expect(f.router.destination == .setup_avatar)
        f.model.photo = Data([1]); f.next = P20AccountTests.value("setup_required", missing: ["street_icon"])
        await f.model.savePhoto(avatar: true); #expect(f.router.destination == .setup_icon)
        f.next = P20AccountTests.value("active"); await f.model.savePhoto(avatar: false)
        #expect(f.router.destination == .welcome_done)
        f.router.finishWelcome(); #expect(f.router.destination == .home)
        #expect(f.uploads.map(\.1) == [true, false])
    }
    @Test func restartUsesFirstMissingStage() async throws {
        for (status, consented, missing, destination) in P20AccountTests.rows {
            let f = try await OnboardingFixture(status: status, consented: consented, missing: missing)
            #expect(f.router.destination == destination)
        }
    }
    @Test func inviteShapeAndInvalidInputAreDifferent() async throws {
        let f = try await OnboardingFixture(consented: true)
        for invalid in ["", "https://example.invalid", String(repeating: "a", count: OnboardingRules.inviteLength), String(repeating: "A", count: OnboardingRules.inviteLength - 1)] {
            await f.model.scan(invalid); #expect(f.model.notInvite && f.calls.isEmpty)
        }
        f.failure = APIError("invalid_input")
        await f.model.scan(String(repeating: "A", count: OnboardingRules.inviteLength))
        #expect(f.model.inviteState == .failed && f.model.error == nil)
        f.model.rescan(); #expect(f.model.inviteState == .scanning && !f.model.notInvite)
    }
    @Test func inviteMembershipRequiredRefreshesWithoutMessage() async throws {
        let f = try await OnboardingFixture(consented: true)
        await f.server.set(P20AccountTests.value("unregistered", consented: false)); f.failure = APIError("membership_required")
        await f.model.scan(String(repeating: "B", count: OnboardingRules.inviteLength))
        #expect(f.router.destination == .consent && f.model.error == nil)
    }
    @Test func nameLengthUsesScalarsBeforeNormalization() async throws {
        #expect(OnboardingRules.validNameLength(String(repeating: "a", count: OnboardingRules.nameMinimum)))
        #expect(OnboardingRules.validNameLength(String(repeating: "a", count: OnboardingRules.nameMaximum)))
        #expect(OnboardingRules.validNameLength("  a  "))
        #expect(!OnboardingRules.validNameLength(String(repeating: "e\u{301}", count: OnboardingRules.nameMaximum)))
        let f = try await OnboardingFixture(status: "setup_required", missing: ["name"])
        for name in ["", String(repeating: "a", count: OnboardingRules.nameMaximum + 1)] {
            f.model.name = name; await f.model.saveName()
            #expect(f.model.errorWord == "invalid_input" && f.model.error?.key == "txt.profile.name_invalid")
        }
        #expect(f.calls.isEmpty)
    }
    @Test func serverNameErrorsKeepInput() async throws {
        let f = try await OnboardingFixture(status: "setup_required", missing: ["name"])
        f.model.name = "synthetic"
        for (word, key) in [("name_taken", "txt.profile.name_taken"), ("invalid_input", "txt.profile.name_invalid"), ("content_blocked", "txt.err.content_blocked")] {
            f.failure = APIError(word); await f.model.saveName()
            #expect(f.model.name == "synthetic" && f.model.error?.key == key && f.model.errorWord == word)
        }
    }
    @Test func declineUnregisteredDeletesAuthOnly() async throws {
        let f = try await OnboardingFixture(); await f.model.decline()
        #expect(f.calls.map(\.0) == ["consent_decline"] && f.clearCount == 1)
        #expect(f.router.destination == .welcome && !f.model.withdrawVisible)
    }
    @Test func declineMemberOpensWithdrawalAndCancelChangesNothing() async throws {
        let f = try await OnboardingFixture(status: "consent_required")
        await f.model.decline(); #expect(f.model.withdrawVisible && f.calls.isEmpty)
        f.model.confirmingWithdraw = true; f.model.cancelWithdrawal(); await f.model.confirmWithdrawal()
        #expect(f.calls.isEmpty && f.clearCount == 0 && f.router.destination == .consent)
    }
    @Test func withdrawalUsesTicketThenClearsAuth() async throws {
        let f = try await OnboardingFixture(status: "consent_required")
        f.model.confirmingWithdraw = true; await f.model.confirmWithdrawal()
        #expect(f.calls.map(\.0) == ["withdraw_prepare", "withdraw_confirm"])
        #expect(f.calls.last?.1["ticket"] == .string("synthetic-ticket"))
        #expect(f.clearCount == 1 && f.router.destination == .welcome)
    }
    @Test func withdrawalErrorsDoNotClearAuth() async throws {
        let f = try await OnboardingFixture(status: "setup_required", missing: ["avatar"])
        for (word, key) in [("attempt_expired", "txt.err.expired"), ("not_found", "txt.err.not_found")] {
            f.failure = APIError(word); f.model.confirmingWithdraw = true; await f.model.confirmWithdrawal()
            #expect(f.clearCount == 0 && f.model.error?.key == key)
        }
    }
    @Test func policyConflictRequiresNewAgreement() async throws {
        let f = try await OnboardingFixture(); await f.consentReady(); f.failure = APIError("version_conflict")
        await f.model.acceptConsent()
        #expect(!f.model.agreed && !f.model.canConsent && f.model.policy.value?["version"] == .string("new"))
        #expect(f.model.error?.key == "txt.err.version_conflict" && f.calls.map(\.0) == ["policy_get", "consent_accept", "policy_get"])
    }
    @Test func reconsentReturnsToSetupOrActive() async throws {
        for status in ["setup_required", "active"] {
            let f = try await OnboardingFixture(status: "consent_required"); await f.consentReady()
            f.next = P20AccountTests.value(status, missing: ["avatar", "street_icon"])
            await f.model.acceptConsent()
            #expect(f.router.destination == (status == "active" ? .home : .setup_avatar))
        }
    }
    @Test func offlineWritesAndCancelledLogoutDoNotSend() async throws {
        let f = try await OnboardingFixture(); await f.consentReady(); f.calls = []
        f.connection.offline = true
        await f.model.acceptConsent(); await f.model.decline(); f.model.name = "sample"; await f.model.saveName()
        f.model.photo = Data([1]); await f.model.savePhoto(avatar: true)
        f.model.confirmingWithdraw = true; await f.model.confirmWithdrawal()
        f.model.confirmingLogout = true; await f.model.confirmLogout()
        #expect(f.calls.isEmpty && f.uploads.isEmpty && f.clearCount == 0 && f.logoutCount == 0)
        #expect(f.model.error?.key == "txt.common.offline_write")
        f.connection.offline = false; await Task.yield(); #expect(f.calls.isEmpty)
        f.model.confirmingLogout = false; await f.model.confirmLogout(); #expect(f.logoutCount == 0)
    }
    @Test func photoDoesNotUploadUntilNextAndFailureKeepsSelection() async throws {
        let f = try await OnboardingFixture(status: "setup_required", missing: ["avatar"])
        await f.model.savePhoto(avatar: true); #expect(f.uploads.isEmpty)
        f.model.photo = Data([1]); #expect(f.uploads.isEmpty)
        f.failure = APIError("version_conflict"); await f.model.savePhoto(avatar: true)
        #expect(f.model.photo == Data([1]) && f.model.error?.key == "txt.profile.upload_failed")
        #expect(OnboardingPresentation.failure(URLError(.notConnectedToInternet), screen: .setup_avatar)?.key == "txt.profile.upload_failed")
        f.model.resetScreen(); #expect(f.model.photo == nil)
    }
    @Test func manualWelcomeCompletionIsGuardedAndCancelsTimer() async throws {
        let auth = try await P20AccountTests().auth(); let server = AccountServer(P20AccountTests.value("setup_required", missing: ["street_icon"]))
        let sleeper = WelcomeSleeper(); let router = AccountRouter(auth: auth, connection: ConnectionState(), sleep: { await sleeper.sleep($0) }, makeAPI: { _ in server })
        router.finishWelcome(); #expect(router.destination == .launch)
        await router.start(); router.finishWelcome(); #expect(router.destination == .setup_icon)
        await server.set(P20AccountTests.value("active")); await router.refresh()
        for _ in 0..<1000 {
            if await sleeper.duration != nil { break }; await Task.yield()
        }
        #expect(await sleeper.duration == DeviceRules.welcomeDuration)
        router.finishWelcome(); #expect(router.destination == .home)
        await server.set(P20AccountTests.value("suspended")); await router.refresh(); router.finishWelcome()
        await sleeper.finish(); await Task.yield(); #expect(router.destination == .blocked_access)
        try await auth.clear(); router.finishWelcome(); #expect(router.destination == .welcome)
    }
    @Test func standardPickerEnablesEditingAndCancelKeepsPhoto() async throws {
        let f = try await OnboardingFixture(); f.model.photo = Data([1])
        let picker = SquarePhotoPicker { result in if let result { f.model.photo = try? result.get() } }
        let coordinator = picker.makeCoordinator()
        coordinator.imagePickerControllerDidCancel(UIImagePickerController())
        #expect(f.model.photo == Data([1]))
        coordinator.imagePickerController(UIImagePickerController(), didFinishPickingMediaWithInfo: [.originalImage: UIImage()])
        #expect(f.model.photo == nil)
    }
}


extension P29bOnboardingTests {
    @Test func policyAndProfileReadsRetainPreviousValuesOnFailure() async throws {
        let f = try await OnboardingFixture()
        #expect(f.model.policy.stateKey == "st.loading" && f.model.profile.stateKey == "st.loading")
        f.readFailure = true; await f.model.loadPolicy(); await f.model.loadProfile()
        #expect(f.model.policy.stateKey == "st.error" && f.model.profile.stateKey == "st.error")
        f.readFailure = false; await f.model.loadPolicy(); await f.model.loadProfile()
        #expect(f.model.policy.stateKey == "st.ready" && f.model.profile.value == "synthetic")
        f.readFailure = true; await f.model.loadPolicy(); await f.model.loadProfile()
        #expect(f.model.policy.stateKey == "st.offline" && f.model.policy.value?["version"] == .string("new"))
        #expect(f.model.profile.stateKey == "st.offline" && f.model.profile.value == "synthetic")
        // この2取得は単一の必須レコード。空は共通部品の呼び出し契約として確認する。
        var empty: LoadPresentation<String> = .empty(Copy("txt.setup.done_message"))
        #expect(empty.stateKey == "st.empty"); empty.failed(); #expect(empty.stateKey == "st.offline")
    }
}

extension P29bOnboardingTests {
    @Test func consentCopyIncludingNumericKeysResolvesAtRuntime() {
        for key in ["txt.consent.age_under13", "txt.consent.age_13_17", "txt.consent.age_18_plus", "txt.consent.under13_blocked"] {
            #expect(Copy(key).text != key)
        }
        let invalid = Copy("txt.profile.name_invalid", String(OnboardingRules.nameMinimum), String(OnboardingRules.nameMaximum)).text
        #expect(!invalid.contains("{0}") && !invalid.contains("{1}"))
    }
}


extension P29bOnboardingTests {
    @Test func consentChecksToggleIndependentlyAndAgeResetsGuardian() async throws {
        let f = try await OnboardingFixture()
        f.model.selectAge("13_17")
        f.model.toggleAgreement()
        #expect(f.model.agreed && !f.model.guardian)
        f.model.toggleGuardian()
        #expect(f.model.agreed && f.model.guardian)
        f.model.toggleAgreement()
        #expect(!f.model.agreed && f.model.guardian)
        f.model.selectAge("18_plus")
        #expect(!f.model.guardian)
        f.model.toggleGuardian()
        #expect(!f.model.guardian)
    }

    @Test func consentSavingPreventsEditsDeclineWithdrawalAndDuplicateSubmission() async throws {
        let f = try await OnboardingFixture(status: "active", consented: false)
        await f.consentReady()
        f.holdConsent = true
        let saving = Task { await f.model.acceptConsent() }
        while f.consentWait == nil { await Task.yield() }
        #expect(f.model.busy && !f.model.canConsent)
        f.model.selectAge("13_17")
        f.model.toggleAgreement()
        f.model.toggleGuardian()
        await f.model.decline()
        f.model.beginWithdrawal()
        await f.model.acceptConsent()
        #expect(f.model.age == "18_plus" && f.model.agreed && !f.model.guardian)
        #expect(!f.model.withdrawVisible && f.clearCount == 0)
        #expect(f.calls.filter { $0.0 == "consent_accept" }.count == 1)
        f.consentWait?.resume()
        await saving.value
        #expect(!f.model.busy)
        f.model.toggleAgreement()
        #expect(!f.model.agreed)
    }
}
