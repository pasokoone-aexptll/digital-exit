#if DEBUG
import SwiftUI

struct SettingsSamples: View {
    static var requested: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "--p34-sample"), args.indices.contains(i+1) else { return nil }
        return args[i+1]
    }
    let sample: String
    @State private var model: SettingsPresentation
    static let profile: JSONValue = .object(["name": .string("あおい"), "avatar_path": .string("sample-avatar")])
    static let icon: JSONValue = .object(["today_path": .null, "contribution_path": .string("sample-avatar")])
    // 本物の招待ではない。実際の文字列は実行時だけ組み立てる。
    static var code: String { String(repeating: "A", count: OnboardingRules.inviteLength) }
    static func list(_ sample: String) -> JSONValue {
        let row: (String, String, String) -> JSONValue = { id, state, date in .object(["id": .string(id), "created_at": .string(date), "state": .string(state), "recipient": state == "used" ? .object(["name": .string("あおい"), "avatar_path": .string("sample-recipient")]) : .null]) }
        return .object(["current": sample == "no_current" ? .null : .object(["id": .string("first"), "code": .string(code), "expires_at": .string("2026-12-31T00:00:00.000Z")]),
            "remaining": .number(sample == "limit" ? 0 : 10), "weekly_limit": .number(10), "paused": .bool(sample == "paused"),
            "history": .array([row("first", "usable", "2026-12-02T00:00:00.000Z"), row("second", "used", "2026-12-01T00:00:00.000Z")])])
    }
    init(sample: String) {
        self.sample = sample
        let model = SettingsPresentation(offline: { false }, api: { operation, _ in
            if sample == "error" { throw ClientFailure.offline }
            return operation == "profile_get" ? Self.profile : operation == "street_icon_get" ? Self.icon : Self.list(sample)
        }, submit: { _ in .null }, upload: { _, _ in }, logout: {})
        model.now = ServerClock.date(.string("2026-12-04T00:00:00.000Z"))!
        model.screen = sample.hasPrefix("profile") ? .profile_edit : sample.hasPrefix("street") ? .street_icon : ["settings", "logout"].contains(sample) ? .settings : .invite
        model.profile = .ready(Self.profile); model.icon = .ready(Self.icon); model.invites = .ready(Self.list(sample)); model.name = sample == "profile" ? "" : "あおい"
        model.confirmingLogout = sample == "logout"; model.revokeID = sample == "revoke" ? "first" : nil
        if sample == "limit" { model.result = "limit" }
        if sample == "profile_saved" { model.result = "saved"; model.message = Copy("txt.common.saved") }
        if sample == "profile_taken" { model.result = "taken"; model.message = Copy("txt.profile.name_taken") }
        if sample == "profile_invalid" { model.result = "invalid"; model.message = Copy("txt.profile.name_invalid", String(OnboardingRules.nameMinimum), String(OnboardingRules.nameMaximum)) }
        if sample == "profile_upload_failed" { model.result = "upload_failed"; model.message = Copy("txt.profile.upload_failed") }
        if sample == "street_uploading" { model.busy = true }
        if sample == "street_failed" { model.result = "failed"; model.message = Copy("txt.profile.upload_failed") }
        if sample == "error" { model.invites = .error(Copy("txt.common.failed")) }
        model.images[StorageImage(path: "sample-avatar")] = Self.sampleImage
        model.images[StorageImage(path: "sample-recipient")] = UIImage(named: DefaultStreetIcon.asset)
        _model = State(initialValue: model)
    }
    static var sampleImage: UIImage? { UIImage(data: Data(base64Encoded: "")!) }
    @State private var ticketFrame: CGRect = .zero
    @State private var ticketShown = false
    @State private var ticketExpanded = false
    @State private var ticketReveal: Double = 0
    @State private var ticketTint: Double = 0
    var body: some View {
        if sample.hasPrefix("ticket") {
            // Home のチケットから招待の画面へ広がる動き（TabContainer と同じ部品）。ticket_open は開いた姿から始める。
            ZStack {
                Color.white.ignoresSafeArea()
                Button { open() } label: { InviteTicket(remaining: 9) }.buttonStyle(.plain)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { ticketFrame = $0 }
                    .padding(.horizontal, 25)
                if ticketShown {
                    TicketMorph(settings: model, start: ticketFrame, expanded: ticketExpanded, reveal: ticketReveal, tint: ticketTint, remaining: 9) {
                        withAnimation(.easeIn(duration: 0.3).delay(0.15)) { ticketReveal = 1 }
                        withAnimation(.smooth(duration: 0.45)) { ticketExpanded = false; ticketTint = 1 } completion: { ticketShown = false }
                    }
                }
            }.task { if sample == "ticket_open" { try? await Task.sleep(for: .milliseconds(300)); open() } }
        } else {
            SettingsScreens(model: model, isOperator: true, back: { _ = model.back() }, bottomBar: AnyView(TabBar(selected: .settings, hasNotifications: false) { _ in }))
        }
    }
    private func open() {
        ticketExpanded = false; ticketReveal = 0; ticketTint = 0; ticketShown = true
        Task { @MainActor in await Task.yield(); withAnimation(.smooth(duration: 0.45)) { ticketExpanded = true } }
    }
}
#endif
