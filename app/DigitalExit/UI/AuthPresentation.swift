import Foundation
import Observation

// spec/03 §1-1。既存の再送間隔は DeviceRules を共用する。
enum AuthRules { static let codeDigits = 6 }

enum AuthFailure {
    enum Operation { case send, verify, review }
    // Supabase Auth の公式一覧を 2026-12-04 に確認。未知の語は一般の失敗にする。
    static func copy(_ error: Error, operation: Operation) -> Copy {
        if operation == .review { return Copy("txt.auth.review_failed") }
        if error as? ClientFailure == .offline { return Copy("txt.common.offline_write") }
        guard let error = error as? APIError else { return Copy("txt.common.failed") }
        switch error.authCode ?? error.word {
        case "otp_expired": return Copy("txt.auth.code_wrong")
        case "email_address_invalid": return Copy("txt.auth.email_invalid")
        case "validation_failed" where operation == .send:
            // otp の可変入力はメールだけ。create_user は AuthSession が固定する。
            return Copy("txt.auth.email_invalid")
        case "over_email_send_rate_limit", "over_request_rate_limit": return Copy("txt.common.rate_limited")
        default: return Copy("txt.common.failed")
        }
    }
}

@MainActor @Observable final class AuthPresentation {
    enum Screen { case welcome, email, code, review }
    var screen: Screen = .welcome
    private(set) var creating = false
    var email = ""
    var password = ""
    var code = ""
    private(set) var busy = false
    private(set) var error: Copy?
    private(set) var registeredNotice = false
    private(set) var awaitingAccount = false
    private(set) var sentAt: TimeInterval?
    // コードを送った先。戻ってメールを変えずに押したら、送り直さずにコードの画面へ戻る。
    private(set) var sentEmail: String?
    // コードが確かめられた。次の画面へ移る前に、成功の印を見せる間（画面が決める。既定は待たない）。
    private(set) var verified = false
    @ObservationIgnored var successPause: Duration = .zero
    @ObservationIgnored private let auth: AuthSession
    @ObservationIgnored private let router: AccountRouter
    @ObservationIgnored private let connection: ConnectionState
    @ObservationIgnored private let now: () -> TimeInterval

    init(auth: AuthSession, router: AccountRouter, connection: ConnectionState,
         now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.auth = auth; self.router = router; self.connection = connection; self.now = now
    }
    var formVisible: Bool { screen != .welcome && !awaitingAccount }
    var remaining: Int { Int(ceil(remainingTime)) }
    // 再送できるまでの残り（秒、小数）。ゲージを時間と一緒に減らすため。
    var remainingTime: TimeInterval {
        guard let sentAt else { return 0 }
        return max(0, DeviceRules.codeResendInterval - (now() - sentAt))
    }
    func choose(create: Bool) {
        guard !busy else { return }
        creating = create; screen = .email; error = nil; registeredNotice = false; verified = false
    }
    func chooseReview() {
        guard !busy else { return }
        creating = false; screen = .review; error = nil; registeredNotice = false
    }
    func back() {
        guard !busy else { return }
        screen = .welcome; email = ""; code = ""; password = ""; error = nil; verified = false
    }
    func changeEmail() {
        guard !busy else { return }
        screen = .email; code = ""; error = nil; verified = false
    }
    func send() async {
        guard !busy else { return }
        // 前に送ってから60秒たつまでは送らない（spec/03 §1-1）。同じ宛先なら、コードはまだ使えるのでコードの画面へ戻る。
        // 別の宛先なら、黙って何もしないのではなく、待つように伝える。
        if remaining > 0 {
            if email == sentEmail { screen = .code; error = nil } else { error = Copy("txt.common.rate_limited") }
            return
        }
        guard !connection.offline else { error = Copy("txt.common.offline_write"); return }
        busy = true; error = nil
        defer { busy = false }
        do {
            try await auth.sendCode(email: email)
            sentAt = now(); sentEmail = email; code = ""; screen = .code
        } catch { self.error = AuthFailure.copy(error, operation: .send) }
    }
    func editCode(_ input: String) async {
        guard !busy, !awaitingAccount else { return }
        code = String(input.filter { $0.isASCII && $0.isNumber }.prefix(AuthRules.codeDigits))
        guard code.count == AuthRules.codeDigits else { return }
        guard !connection.offline else { error = Copy("txt.common.offline_write"); return }
        busy = true; error = nil
        defer { busy = false }
        do {
            try await auth.login(email: email, code: code)
            verified = true
            if successPause > .zero { try? await Task.sleep(for: successPause) }
            await authenticated()
        } catch { self.error = AuthFailure.copy(error, operation: .verify) }
    }
    func loginReview() async {
        guard !busy else { return }
        guard !connection.offline else { error = Copy("txt.auth.review_failed"); return }
        busy = true; error = nil
        defer { busy = false; password = "" }
        do {
            try await auth.loginReview(email: email, password: password)
            await authenticated()
        } catch { self.error = AuthFailure.copy(error, operation: .review) }
    }
    private func authenticated() async {
        email = ""; password = ""; code = ""; awaitingAccount = true
        await router.refresh()
        accountUpdated()
    }
    func accountUpdated() {
        guard awaitingAccount else { return }
        if let account = router.account {
            registeredNotice = creating && account.status != .unregistered
            awaitingAccount = false; screen = .welcome; creating = false
        } else if router.destination == .welcome {
            awaitingAccount = false; screen = .welcome; creating = false
        }
    }
    func signedOut() { back(); registeredNotice = false; awaitingAccount = false; sentAt = nil }
}

@MainActor @Observable final class BlockedPresentation {
    var confirmingLogout = false
    private(set) var busy = false
    private(set) var error: Copy?
    func askLogout(offline: Bool) {
        guard !busy else { return }
        if offline { error = Copy("txt.common.offline_write"); return }
        error = nil; confirmingLogout = true
    }
    func cancelLogout() { confirmingLogout = false }
    func confirmLogout(offline: Bool, action: () async throws -> Void) async {
        guard confirmingLogout, !busy else { return }
        confirmingLogout = false
        guard !offline else { error = Copy("txt.common.offline_write"); return }
        busy = true; error = nil
        defer { busy = false }
        do { try await action() }
        catch { self.error = Copy(error as? ClientFailure == .offline ? "txt.common.offline_write" : "txt.common.failed") }
    }
}
