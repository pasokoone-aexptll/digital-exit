#if DEBUG
import SwiftUI

@MainActor struct OnboardingSamples: View {
    static var requested: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "--p29b-sample"), args.indices.contains(index + 1) else { return nil }
        return args[index + 1]
    }
    let sample: String
    @State private var model: OnboardingPresentation
    init(sample: String) {
        self.sample = sample
        let connection = ConnectionState()
        let transport = HTTPTransport(configuration: BackendConfiguration(url: URL(string: "https://example.invalid")!, publicKey: ""))
        let auth = try! AuthSession(transport: transport, store: SampleCredentials())
        let router = AccountRouter(auth: auth, connection: connection, makeAPI: { id in
            StreetClient(transport: transport, auth: auth, connection: connection, sessionID: id)
        })
        let model = OnboardingPresentation(router: router, connection: connection,
            api: { _, _ in .object(["name": .string("sample")]) }, upload: { _, _ in }, clear: {}, logout: {})
        model.policy = .ready(.object(["version": .string("sample"), "terms_url": .string("https://example.invalid/terms"), "privacy_url": .string("https://example.invalid/privacy")]))
        model.profile = .ready("sample")
        model.age = sample == "consent-under13" ? "under13" : "13_17"
        model.agreed = sample != "consent_unchecked"; model.guardian = true
        model.busy = sample.hasSuffix("saving") || sample.hasSuffix("uploading") || sample.hasSuffix("working")
        model.cameraDenied = sample.hasSuffix("camera_denied")
        model.notInvite = sample.hasSuffix("not_invite")
        model.inviteState = sample.hasPrefix("invite_scan") ? .scanning : sample.hasSuffix("accepted") ? .accepted : sample.hasSuffix("failed") ? .failed : .checking
        if sample.hasSuffix("taken") { model.errorWord = "name_taken"; model.error = Copy("txt.profile.name_taken") }
        if sample.hasSuffix("invalid") { model.errorWord = "invalid_input"; model.error = Copy("txt.profile.name_invalid", String(OnboardingRules.nameMinimum), String(OnboardingRules.nameMaximum)) }
        if sample.hasSuffix("failed") { model.error = Copy("txt.profile.upload_failed") }
        if sample.hasPrefix("setup_avatar") || sample.hasPrefix("setup_icon") {
            let format = UIGraphicsImageRendererFormat(); format.scale = 1
            model.photo = UIGraphicsImageRenderer(size: CGSize(width: DeviceRules.imageMaxSide, height: DeviceRules.imageMaxSide), format: format).image { c in
                UIColor.systemTeal.setFill(); c.fill(CGRect(x: 0, y: 0, width: DeviceRules.imageMaxSide, height: DeviceRules.imageMaxSide))
            }.jpegData(compressionQuality: 1)
        }
        if sample == "welcome_done_photo" {
            // 写真が枠と一緒に大きくなるかを見るための、模様の入った写真。
            let format = UIGraphicsImageRendererFormat(); format.scale = 1
            model.avatar = UIGraphicsImageRenderer(size: CGSize(width: DeviceRules.imageMaxSide, height: DeviceRules.imageMaxSide), format: format).image { c in
                UIColor.systemTeal.setFill(); c.fill(CGRect(x: 0, y: 0, width: DeviceRules.imageMaxSide, height: DeviceRules.imageMaxSide))
                UIColor.systemOrange.setFill(); c.cgContext.fillEllipse(in: CGRect(x: 128, y: 128, width: 256, height: 256))
            }.jpegData(compressionQuality: 1)
        }
        _model = State(initialValue: model)
    }
    var body: some View {
        Group {
            if sample.hasPrefix("consent") { ConsentScreen(model: model) }
            else if sample.hasPrefix("withdraw") { WithdrawScreen(model: model, cancel: {}) }
            else if sample.hasPrefix("invite_scan") { InviteScanScreen(model: model, sample: true, sampleCamera: sample != "invite_scan") }
            else if sample.hasPrefix("invite_checking") { InviteScanScreen(model: model, sample: true) }
            else if sample.hasPrefix("setup_name") { SetupStage(model: model, step: .name) }
            else if sample.hasPrefix("setup_avatar") { SetupStage(model: model, step: .avatar) }
            else if sample.hasPrefix("setup_icon") { SetupStage(model: model, step: .icon) }
            else { WelcomeDoneScreen(model: model) }
        }
    }
}
private struct SampleCredentials: CredentialStore {
    func read() throws -> LoginCredentials? { nil }
    func write(_ credentials: LoginCredentials) throws {}
    func remove() throws {}
}
#endif
