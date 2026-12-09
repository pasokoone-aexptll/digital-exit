import Foundation
import Observation

// spec/03 §1-1 と spec/00 の招待QR。表示・検証・テストで共有する。
enum OnboardingRules {
    static let nameMinimum = 1
    static let nameMaximum = 10
    static let inviteLength = 16
    static func validNameLength(_ name: String) -> Bool {
        (nameMinimum...nameMaximum).contains(name.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.count)
    }
    static func validInvite(_ code: String) -> Bool {
        code.utf8.count == inviteLength && code.utf8.allSatisfy { (48...57).contains($0) || (65...90).contains($0) }
    }
}

@MainActor @Observable final class OnboardingPresentation {
    enum InviteState { case scanning, checking, accepted, failed }
    let router: AccountRouter
    let connection: ConnectionState
    var age = ""
    var guardian = false
    var agreed = false
    var name = ""
    var photo: Data?
    // 完了の画面で使う、送れたプロフィール写真（初期設定の間だけ持つ）。
    var avatar: Data?
    var policy: LoadPresentation<JSONValue> = .loading
    var profile: LoadPresentation<String> = .loading
    var busy = false
    var error: Copy?
    var errorWord: String?
    var inviteState: InviteState = .scanning
    var cameraDenied = false
    var notInvite = false
    var withdrawVisible = false
    var confirmingWithdraw = false
    var confirmingLogout = false
    @ObservationIgnored private let api: @MainActor (String, [String: JSONValue]) async throws -> JSONValue
    @ObservationIgnored private let upload: @MainActor (Data, Bool) async throws -> Void
    @ObservationIgnored private let clear: @MainActor () async throws -> Void
    @ObservationIgnored private let logout: @MainActor () async throws -> Void
    @ObservationIgnored private var revision = UUID()
    init(router: AccountRouter, connection: ConnectionState,
         api: @escaping @MainActor (String, [String: JSONValue]) async throws -> JSONValue,
         upload: @escaping @MainActor (Data, Bool) async throws -> Void,
         clear: @escaping @MainActor () async throws -> Void, logout: @escaping @MainActor () async throws -> Void) {
        self.router = router; self.connection = connection; self.api = api
        self.upload = upload; self.clear = clear; self.logout = logout
    }
    var member: Bool { router.account?.status != .unregistered }
    static func canConsent(age: String, guardian: Bool, agreed: Bool) -> Bool {
        agreed && (age == "18_plus" || (age == "13_17" && guardian))
    }
    var canConsent: Bool {
        Self.canConsent(age: age, guardian: guardian, agreed: agreed) && policy.value?["version"].string != nil && !busy
    }
    func selectAge(_ value: String) {
        guard !busy else { return }
        age = value; guardian = false
    }
    func toggleAgreement() {
        guard !busy else { return }
        agreed.toggle()
    }
    func toggleGuardian() {
        guard !busy, age == "13_17" else { return }
        guardian.toggle()
    }
    func resetScreen() {
        revision = UUID(); photo = nil; error = nil; errorWord = nil
        inviteState = .scanning; notInvite = false; busy = false
        confirmingWithdraw = false; confirmingLogout = false; withdrawVisible = false
        if router.destination == .welcome || router.destination == .launch {
            name = ""; age = ""; guardian = false; agreed = false; policy = .loading; profile = .loading; avatar = nil
        }
    }
    func loadPolicy() async {
        let id = revision
        do {
            let value = try await api("policy_get", [:])
            guard id == revision else { return }
            guard value["version"].string != nil, value["terms_url"].string != nil, value["privacy_url"].string != nil else { throw ClientFailure.invalidResponse }
            policy = .ready(value)
        } catch { if id == revision { policy.failed() } }
    }
    func loadProfile() async {
        let id = revision
        do {
            let value = try await api("profile_get", [:])
            guard id == revision else { return }
            if let name = value["name"].string { profile = .ready(name) }
            else { throw ClientFailure.invalidResponse }
        } catch { if id == revision { profile.failed() } }
    }
    static func failure(_ error: Error, screen: AccountRouter.Destination) -> Copy? {
        if error as? ClientFailure == .offline { return Copy("txt.common.offline_write") }
        if (error as? APIError)?.word == "membership_required" { return nil }
        if screen == .setup_avatar || screen == .setup_icon { return Copy("txt.profile.upload_failed") }
        guard let word = (error as? APIError)?.word else { return Copy("txt.common.failed") }
        if screen == .setup_name {
            if word == "name_taken" { return Copy("txt.profile.name_taken") }
            if word == "invalid_input" { return Copy("txt.profile.name_invalid", String(OnboardingRules.nameMinimum), String(OnboardingRules.nameMaximum)) }
        }
        switch word {
        case "unauthorized": return Copy("txt.err.unauthorized")
        case "content_blocked": return Copy("txt.err.content_blocked")
        case "version_conflict": return Copy("txt.err.version_conflict")
        case "rate_limited": return Copy("txt.common.rate_limited")
        case "attempt_expired": return Copy("txt.err.expired")
        case "not_found": return Copy("txt.err.not_found")
        default: return Copy("txt.common.failed")
        }
    }
    func perform(screen: AccountRouter.Destination? = nil, _ work: () async throws -> Void) async {
        guard !busy else { return }
        guard !connection.offline else { error = Copy("txt.common.offline_write"); return }
        let id = revision; let screen = screen ?? router.destination
        busy = true; error = nil; errorWord = nil
        defer { if id == revision { busy = false } }
        do { try await work() }
        catch {
            guard id == revision else { return }
            errorWord = (error as? APIError)?.word
            self.error = Self.failure(error, screen: screen)
            if errorWord == "membership_required" { await router.refresh() }
        }
    }
    func acceptConsent() async {
        guard canConsent else { return }
        await perform {
            do {
                _ = try await api("consent_accept", ["age_band": .string(age), "guardian_declared": .bool(guardian),
                    "terms_accepted": .bool(agreed), "policy_version": policy.value?["version"] ?? .null])
                await router.refresh()
            } catch let error as APIError where error.word == "version_conflict" {
                agreed = false; await loadPolicy(); throw error
            }
        }
    }
    func beginWithdrawal() { guard !busy else { return }; error = nil; errorWord = nil; confirmingWithdraw = false; withdrawVisible = true }
    func decline() async {
        guard !busy else { return }
        if member { beginWithdrawal(); return }
        await perform { _ = try await api("consent_decline", [:]); try await clear() }
    }
    func scan(_ code: String) async {
        guard inviteState == .scanning, !busy else { return }
        guard OnboardingRules.validInvite(code) else { notInvite = true; return }
        await perform {
            inviteState = .checking
            do {
                _ = try await api("invite_accept", ["code": .string(code)])
                inviteState = .accepted
                await router.refresh()
            } catch let error as APIError where error.word == "invalid_input" {
                inviteState = .failed
            } catch { inviteState = .scanning; throw error }
        }
    }
    func rescan() { inviteState = .scanning; error = nil; notInvite = false }
    func saveName() async {
        await perform {
            guard OnboardingRules.validNameLength(name) else { throw APIError("invalid_input") }
            _ = try await api("profile_save", ["name": .string(name)])
            await router.refresh()
        }
    }
    func savePhoto(avatar: Bool) async {
        guard let photo else { return }
        await perform { try await upload(photo, avatar); if avatar { self.avatar = photo } }
    }
    func confirmWithdrawal() async {
        guard confirmingWithdraw else { return }
        confirmingWithdraw = false
        await perform(screen: .home) {
            let value = try await api("withdraw_prepare", [:])
            guard value["ticket"].string != nil else { throw ClientFailure.invalidResponse }
            _ = try await api("withdraw_confirm", ["ticket": value["ticket"]])
            try await clear(); withdrawVisible = false
        }
    }
    func cancelWithdrawal() { confirmingWithdraw = false }
    func confirmLogout() async {
        guard confirmingLogout else { return }
        confirmingLogout = false
        await perform { try await logout() }
    }
}
