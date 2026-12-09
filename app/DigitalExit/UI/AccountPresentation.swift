import Foundation
import Observation

@MainActor @Observable final class AccountPresentation {
    enum Step { case email, currentCode, newCode }
    var user: LoadPresentation<JSONValue> = .loading
    var newEmail = ""
    var code = ""
    var step: Step = .email
    var rememberedStep: Step?
    var changing = false
    var pending = false
    var result: String?
    var message: Copy?
    var busy = false
    private var revision = UUID()
    let offline: () -> Bool
    let fetch: () async throws -> JSONValue
    let change: (String) async throws -> Void
    let verify: (String, String) async throws -> Void
    init(offline: @escaping () -> Bool, fetch: @escaping () async throws -> JSONValue,
         change: @escaping (String) async throws -> Void, verify: @escaping (String, String) async throws -> Void) {
        self.offline = offline; self.fetch = fetch; self.change = change; self.verify = verify
    }
    var email: String { user.value?["email"].string ?? "" }
    func refresh() async {
        do {
            let value = try await fetch(); user = .ready(value)
            if !changing { pending = !(value["new_email"].string ?? "").isEmpty }
        } catch { user.failed() }
    }
    func begin() {
        guard !busy else { return }
        newEmail = user.value?["new_email"].string ?? ""; step = .email
        changing = true; pending = false; result = nil; message = nil
    }
    func resume() {
        begin(); step = rememberedStep ?? .email
        result = step == .currentCode ? "sent" : step == .newCode ? "one_left" : nil
    }
    func cancel() {
        if busy { rememberedStep = nil }
        revision = UUID(); changing = false; pending = false; code = ""; result = nil; message = nil
    }
    var canSubmit: Bool { !busy && (step == .email ? !newEmail.isEmpty : code.count == AuthRules.codeDigits) }
    func submit() async {
        guard canSubmit else { return }
        guard !offline() else { result = "failed"; message = Copy("txt.common.offline_write"); return }
        let currentStep = step, draft = newEmail, token = code, generation = revision
        busy = true; message = nil
        defer { busy = false }
        do {
            if currentStep == .email { try await change(draft) }
            else { try await verify(currentStep == .currentCode ? email : draft, token) }
            guard generation == revision else { return }
            code = ""
            switch currentStep {
            case .email:
                step = .currentCode; rememberedStep = step; result = "sent"
                if case .object(var value) = user.value { value["new_email"] = .string(draft); user = .ready(.object(value)) }
            case .currentCode: step = .newCode; rememberedStep = step; result = "one_left"
            case .newCode:
                let value = try await fetch()
                guard generation == revision else { return }
                user = .ready(value)
                guard value["email"].string == draft, (value["new_email"].string ?? "").isEmpty else { throw ClientFailure.invalidResponse }
                rememberedStep = nil; pending = false; result = "done"
            }
        } catch {
            guard generation == revision else { return }
            result = "failed"; message = AuthFailure.copy(error, operation: currentStep == .email ? .send : .verify)
            // 応答が失われた場合は確認済み段階を推測しない。
            if error as? ClientFailure == .offline { rememberedStep = nil }
        }
    }
}
