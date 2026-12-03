#if DEBUG
import SwiftUI

// 比較専用。通常起動では作らず、通信もキーチェーンも使わない。
private struct SampleCredentials: CredentialStore {
    func read() -> LoginCredentials? { nil }
    func write(_ credentials: LoginCredentials) throws { throw ClientFailure.storage }
    func remove() {}
}
struct AuthSamples: View {
    static var requested: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "--p29-sample"), args.indices.contains(index + 1) else { return nil }
        return args[index + 1]
    }
    let sample: String
    @State private var model: AuthPresentation
    init(sample: String) {
        self.sample = sample
        let transport = HTTPTransport(configuration: BackendConfiguration(url: URL(string: "https://example.invalid")!, publicKey: ""))
        let auth = try! AuthSession(transport: transport, store: SampleCredentials())
        let connection = ConnectionState()
        let router = AccountRouter(auth: auth, connection: connection) { id in
            StreetClient(transport: transport, auth: auth, connection: connection, sessionID: id)
        }
        let flow = AuthPresentation(auth: auth, router: router, connection: connection)
        flow.choose(create: sample != "auth_email_login")
        if sample.hasPrefix("auth_code") { flow.code = String(repeating: "1", count: AuthRules.codeDigits) }
        _model = State(initialValue: flow)
    }
    var body: some View {
        switch sample {
        case "welcome": WelcomeScreen(create: {}, login: {}, review: {})
        case "auth_email", "auth_email_login", "auth_email_sending": AuthEmailScreen(model: model, sampleSending: sample == "auth_email_sending")
        case "auth_code", "auth_code_verifying", "auth_code_registered":
            AuthCodeScreen(model: model, sampleState: sample == "auth_code_verifying" ? "verifying" : sample == "auth_code_registered" ? "registered" : "ready")
        case "review_login": ReviewLoginScreen(model: model)
        case "blocked_access", "blocked_access_suspended", "blocked_access_withdrawn":
            BlockedAccessScreen(suspended: sample != "blocked_access_withdrawn", offline: false, logout: {}, withdraw: {})
        default: LaunchScreen(done: sample == "launch_done", offline: sample == "launch_offline", retry: {})
        }
    }
}
#endif
