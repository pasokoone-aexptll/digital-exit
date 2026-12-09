#if DEBUG
import SwiftUI

struct SafetySamples: View {
    static var requested: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "--p34b-sample"), args.indices.contains(index + 1) else { return nil }
        return args[index + 1]
    }
    let sample: String
    @State private var safety: SafetyPresentation
    @State private var account: AccountPresentation
    @State private var settings: SettingsPresentation
    private var bar: AnyView { AnyView(TabBar(selected: .settings, hasNotifications: false) { _ in }) }
    static let person: JSONValue = .object(["id": .string("sample"), "name": .string("あおい"), "avatar_path": .string("avatar"), "avatar_version": .number(1)])
    init(sample: String) {
        self.sample = sample
        let person: JSONValue = sample.hasPrefix("blocks") ? .object(["id": .string("sample"), "name": .string("nyan_x"), "avatar_path": .string("avatar"), "avatar_version": .number(1)]) : Self.person
        let value: JSONValue = .object(["person": person, "blocked_by_me": .bool(false)])
        let model = SafetyPresentation(offline: { false }, api: { op, payload in
            if sample == "blocks_error" { throw ClientFailure.offline }
            if sample == "person_gone" { throw APIError("not_found") }
            if op == "profile_view" { return value }
            if op == "block_list" { return .object(["people": .array(sample == "blocks_empty" ? [] : [person])]) }
            if op == "block_set" { return .object(["blocked": payload["blocked"] ?? .bool(true)]) }
            if op == "member_search" { return .object(["people": .array(["blocks_empty", "blocks_results_empty"].contains(sample) ? [] : [person])]) }
            return .object(["id": .string("report")])
        })
        if ["blocks_results_empty", "blocks_found"].contains(sample) { model.query = "sample" }
        model.images[StorageImage(path: "avatar")] = Self.sampleImage(block: false)
        if sample.hasPrefix("person") { model.openPerson(person); model.person = .ready(value); model.gone = sample == "person_gone" }
        if sample.hasPrefix("report") {
            model.openReport(.avatar(person))
            if sample == "report_sent" { model.reportState = "sent"; model.message = Copy("txt.report.sent") }
            if sample == "report_failed" { model.reportState = "failed"; model.message = Copy("txt.report.failed") }
            if sample == "report_rate_limited" { model.reportState = "rate_limited"; model.message = Copy("txt.common.rate_limited") }
            if sample != "report" { model.reason = "other" }
        }
        if sample == "blocks_confirm" { model.askBlock(id: "sample", blocked: true) }
        _safety = State(initialValue: model)
        let email = "name" + "@" + "example.com"
        let pending = sample == "account_pending"
        let account = AccountPresentation(offline: { false }, fetch: { .object(["email": .string(email), "new_email": .string(pending ? "new" + "@" + "example.com" : "")]) }, change: { _ in }, verify: { _, _ in })
        account.user = .ready(.object(["email": .string(email)]))
        if sample != "account" && sample.hasPrefix("account") {
            account.changing = true
            if sample == "account_pending" { account.pending = true }
            if ["account_sent", "account_one_left", "account_failed"].contains(sample) {
                account.step = sample == "account_one_left" ? .newCode : .currentCode
                account.code = String(repeating: "1", count: AuthRules.codeDigits)
                account.result = sample == "account_one_left" ? "one_left" : "sent"
            }
            if sample == "account_failed" { account.result = "failed"; account.message = Copy("txt.auth.code_wrong") }
            if sample == "account_done" { account.result = "done" }
        }
        _account = State(initialValue: account)
        let settings = SettingsPresentation(offline: { false }, api: { _, _ in .null }, submit: { _ in .null }, upload: { _, _ in }, logout: {})
        settings.confirmingLogout = sample == "logout"
        _settings = State(initialValue: settings)
    }
    var body: some View {
        Group {
            // 実機と同じく、設定の NavigationStack に push したブロックの画面（下にタブのバーの場所）。
            if sample == "blocks_nested" {
                GeometryReader { frame in
                    SettingsScreens(model: settings, back: {}, bottomBar: AnyView(Color.clear.frame(height: ComponentStyle.tabHeight)),
                        safetyPage: .constant("blocks"), safetyContent: { _ in AnyView(BlocksScreen(model: safety, back: {}, bottomBar: AnyView(EmptyView()))) })
                        .frame(width: frame.size.width, height: frame.size.height)
                }.ignoresSafeArea(.keyboard)
                    .overlay { VStack(spacing: 0) { Spacer(minLength: 0); TabBar(selected: .settings, hasNotifications: false) { _ in } }.ignoresSafeArea(.all, edges: .bottom) }
            }
            else if sample.hasPrefix("blocks") { BlocksScreen(model: safety, back: {}, bottomBar: bar) }
            else if sample.hasPrefix("person") { PersonScreen(model: safety, bottomBar: bar) }
            else if sample.hasPrefix("report") { ReportScreen(model: safety, bottomBar: bar) }
            else { AccountScreen(model: account, settings: settings, back: {}, withdraw: {}, bottomBar: bar) }
        }.statusBarHidden().environment(\.safety, safety)
    }
    static func sampleImage(block: Bool) -> UIImage? {
        let encoded = block ? "" : ""
        return Data(base64Encoded: encoded).flatMap(UIImage.init(data:))
    }
}
#endif
