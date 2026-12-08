import SwiftUI

// Figma の 393×852 の配置。縦が短い場合はスクロールして入力と操作を残す。
struct AuthCanvas<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                ZStack(alignment: .topLeading) { content() }
                    .frame(width: geometry.size.width, height: max(852, geometry.size.height), alignment: .topLeading)
            }.scrollIndicators(.hidden)
                .background(Color(white: 246 / 255)).foregroundStyle(.black)
        }.ignoresSafeArea(.container).preferredColorScheme(.light).statusBarHidden()
    }
}
private extension View {
    func authSlot(_ y: CGFloat, inset: CGFloat = 25) -> some View {
        frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, inset).padding(.top, y)
    }
    func authField() -> some View {
        font(ComponentStyle.rounded(17, .semibold)).padding(.horizontal, 18).frame(height: 53)
            .background(.white, in: .capsule).textInputAutocapitalization(.never).autocorrectionDisabled()
    }
}
struct AuthButton: View {
    let copy: Copy
    var tint: Color = .blue
    let action: () -> Void
    var body: some View {
        Button(action: action) { CopyText(copy).font(ComponentStyle.rounded(17, .semibold)).foregroundStyle(.white).frame(maxWidth: .infinity) }
            .buttonStyle(.glassProminent).tint(tint).controlSize(.large).accessibilityLabel(copy.text)
    }
}
struct AuthLogo: View {
    var width: CGFloat
    var body: some View {
        // superassets/電信.svg（96×40）。字形の大きさは前の素材と同じ（1単位＝width/94）。
        Image("auth-logo").resizable().frame(width: width * 96 / 94, height: width * 40 / 94)
            .frame(width: width, height: width * 30.999 / 94).accessibilityHidden(true)
    }
}
struct ExitArtwork: View {
    let width: CGFloat
    var animated = false
    var height: CGFloat = 180
    var body: some View {
        ZStack(alignment: .topLeading) {
            Image("auth-exit").resizable().frame(width: width * 0.7451, height: height * 0.9815)
                .offset(x: width * 0.2549, y: height * 0.0185)
            // Figma の Vector の元の変換を、部品の寸法へ合わせる。
            let boxWidth = width * 0.5227
            let boxHeight: CGFloat = height * 0.4436
            let vectorWidth = hypot(0.606944 * boxWidth, 0.357944 * boxHeight)
            let vectorHeight = hypot(0.393056 * boxWidth, 0.642056 * boxHeight)
            // 通知が空のときの動き：人がドアの中へ、ゆっくり入ってきて止まり、しばらくして消える。人はドアの形で切る
            // （ドアの左の端は少しずつ見えるようにする。mock 7「通知(まだ何もない時)」）。オーナーの指示 2026-12-08。
            ZStack(alignment: .topLeading) {
                Image("auth-person").resizable().frame(width: vectorWidth, height: vectorHeight)
                    .transformEffect(CGAffineTransform(a: -0.606944 * boxWidth / vectorWidth,
                        b: -0.357944 * boxHeight / vectorWidth, c: -0.393056 * boxWidth / vectorHeight,
                        d: 0.642056 * boxHeight / vectorHeight, tx: boxWidth, ty: 0.357944 * boxHeight))
                    .keyframeAnimator(initialValue: ExitArtworkMotion(), repeating: animated) { content, value in
                        content.offset(x: animated ? value.x * width / 264 : 0, y: animated ? value.y * width / 264 : 0)
                            .opacity(animated ? value.opacity : 1)
                    } keyframes: { _ in
                        KeyframeTrack(\.x) {
                            CubicKeyframe(0, duration: 1.4); LinearKeyframe(0, duration: 3.2); LinearKeyframe(-55.584969, duration: 0.01); LinearKeyframe(-55.584969, duration: 0.6)
                        }
                        KeyframeTrack(\.y) {
                            CubicKeyframe(0, duration: 1.4); LinearKeyframe(0, duration: 3.2); LinearKeyframe(-27.304834, duration: 0.01); LinearKeyframe(-27.304834, duration: 0.6)
                        }
                        KeyframeTrack(\.opacity) {
                            CubicKeyframe(1, duration: 0.6); LinearKeyframe(1, duration: 3.6); CubicKeyframe(0, duration: 0.4); LinearKeyframe(0, duration: 0.61)
                        }
                    }
            }.frame(width: width, height: height, alignment: .topLeading)
                .mask(alignment: .topLeading) {
                    if animated {
                        // ドアの四角（exit.svg の 0…76.3954 × 0…113.536）。
                        LinearGradient(stops: [.init(color: .white.opacity(0), location: 0), .init(color: .white, location: 0.3), .init(color: .white, location: 1)], startPoint: .leading, endPoint: .trailing)
                            .frame(width: width * 0.7451 * 76.3954 / 196.716, height: height * 0.9815 * 113.536 / 311.072)
                            .offset(x: width * 0.2549, y: height * 0.0185)
                    } else { Color.white }
                }
        }.frame(width: width, height: height, alignment: .topLeading).accessibilityHidden(true)
    }
}

private struct ExitArtworkMotion {
    var x = -55.584969, y = -27.304834, opacity = 0.0
}

struct LaunchScreen: View {
    var done = false
    var offline = false
    let retry: () -> Void
    var body: some View {
        Group {
            if offline {
                AccessStatusCanvas {
                    CopyText(Copy("txt.common.offline_read")).accessibilityIdentifier("launch.st.offline")
                } actions: {
                    AccessStatusButton(copy: Copy("txt.common.retry"), action: retry)
                        .accessibilityIdentifier("launch.act.retry")
                }
            } else {
                AuthCanvas {
                    VStack(spacing: 57.342) {
                        AuthLogo(width: 190)
                        ExitArtwork(width: 133)
                    }.frame(maxWidth: .infinity).padding(.top, 310)
                    if done { Color.clear.accessibilityIdentifier("launch.st.done") }
                    else { Color.clear.accessibilityIdentifier("launch.st.playing") }
                }
            }
        }.accessibilityIdentifier("launch")
    }
}
// 仮の演出。長さは仕様の値ではない。オーナーの素材と再生完了通知をここへ差し替える。
struct TemporaryLaunch: View {
    let completed: () -> Void
    @State private var done = false
    var body: some View {
        LaunchScreen(done: done, retry: {})
            .task {
                do {
                    try await Task.sleep(for: .milliseconds(450)) // 仮
                    done = true
                    try await Task.sleep(for: .milliseconds(150)) // 仮
                    completed()
                } catch { }
            }
    }
}
struct WelcomeScreen: View {
    let create: () -> Void
    let login: () -> Void
    let review: () -> Void
    var body: some View {
        AuthCanvas {
            AuthLogo(width: 150).authSlot(225)
            CopyText(Copy("txt.auth.welcome_title")).font(ComponentStyle.rounded(32, .semibold))
                .authSlot(290).accessibilityIdentifier("welcome.title")
            Image("auth-cloud").resizable().frame(width: 362.712, height: 246.358).offset(x: 155, y: 365).accessibilityHidden(true)
            VStack(spacing: 14) {
                AuthButton(copy: Copy("txt.auth.create_account"), tint: .green, action: create).accessibilityIdentifier("welcome.act.create")
                AuthButton(copy: Copy("txt.auth.have_account"), action: login).accessibilityIdentifier("welcome.act.login")
                Button(action: review) { CopyText(Copy("txt.auth.review_entry")).frame(maxWidth: .infinity) }
                    .font(ComponentStyle.rounded(14, .semibold)).foregroundStyle(Color(white: 158 / 255))
                    .accessibilityLabel(Copy("txt.auth.review_entry").text).accessibilityIdentifier("welcome.act.review_entry")
            }.authSlot(610)
        }.accessibilityIdentifier("welcome")
    }
}
struct AuthEmailScreen: View {
    @Bindable var model: AuthPresentation
    var sampleSending = false
    var body: some View {
        AuthCanvas {
            Button(action: model.back) { Image(systemName: "chevron.left").font(.system(size: 20, weight: .semibold)).frame(width: 36, height: 36) }
                .buttonStyle(.glass).buttonBorderShape(.circle).foregroundStyle(.black)
                .accessibilityLabel(Copy("txt.common.back").text).authSlot(62, inset: 23).accessibilityIdentifier("auth_email.act.back")
            CopyText(Copy(model.creating ? "txt.auth.email_title_create" : "txt.auth.email_title_login"))
                .font(ComponentStyle.rounded(22, .semibold)).authSlot(150).accessibilityIdentifier("auth_email.title")
            TextField("", text: $model.email, prompt: Text(verbatim: Copy("txt.auth.email_placeholder").text).foregroundColor(Color(white: 168 / 255)))
                .keyboardType(.emailAddress).textContentType(.emailAddress).authField().authSlot(250)
                .accessibilityLabel(Copy("txt.auth.email_placeholder").text).accessibilityIdentifier("auth_email.act.email")
            if model.busy || sampleSending {
                AuthStatus(copy: Copy("txt.auth.sending")).authSlot(530, inset: 35).accessibilityIdentifier("auth_email.st.sending")
            }
            if let error = model.error {
                AuthStatus(copy: error).authSlot(565, inset: 35).accessibilityIdentifier("auth_email.error")
            }
            AuthButton(copy: Copy("txt.auth.send_code")) { Task { await model.send() } }
                .authSlot(620).accessibilityIdentifier("auth_email.act.send")
        }.disabled(model.busy || sampleSending).accessibilityIdentifier("auth_email")
    }
}
struct AuthStatus: View {
    let copy: Copy
    var body: some View {
        CopyText(copy).font(ComponentStyle.rounded(14, .semibold)).foregroundStyle(Color(white: 158 / 255))
            .multilineTextAlignment(.center).frame(maxWidth: .infinity)
    }
}
struct RegisteredNotice: View {
    var body: some View {
        AuthStatus(copy: Copy("txt.auth.already_registered")).accessibilityIdentifier("auth_code.st.registered_notice")
    }
}
struct AuthCodeScreen: View {
    @Bindable var model: AuthPresentation
    var sampleState: String?
    @FocusState private var focused: Bool
    var body: some View {
        AuthCanvas {
            AuthLogo(width: 112).authSlot(95)
            CopyText(Copy("txt.auth.code_sent", String(AuthRules.codeDigits))).font(ComponentStyle.rounded(22, .semibold))
                .authSlot(190).accessibilityIdentifier("auth_code.sent")
            CodeBoxes(code: Binding(get: { model.code }, set: { value in Task { await model.editCode(value) } }), label: Copy("txt.auth.code_sent", String(AuthRules.codeDigits)))
                .authSlot(243).accessibilityIdentifier("auth_code.act.code")
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let remaining = sampleState == nil ? model.remaining : Int(DeviceRules.codeResendInterval)
                ZStack(alignment: .topLeading) {
                    if remaining > 0 {
                        CopyText(Copy("txt.auth.resend_wait", String(remaining))).font(ComponentStyle.rounded(13, .semibold))
                            .foregroundStyle(Color(white: 158 / 255)).authSlot(321).accessibilityIdentifier("auth_code.resend_wait")
                    }
                AuthButton(copy: Copy("txt.auth.resend")) { Task { await model.send() } }
                    .disabled(remaining > 0 || model.busy).authSlot(650).accessibilityIdentifier("auth_code.act.resend")
                }
            }
            if model.busy || sampleState == "verifying" {
                AuthStatus(copy: Copy("txt.auth.verifying")).authSlot(610, inset: 35).accessibilityIdentifier("auth_code.st.verifying")
            }
            if sampleState == "registered" { RegisteredNotice().authSlot(610, inset: 35) }
            if let error = model.error { AuthStatus(copy: error).authSlot(560, inset: 35).accessibilityIdentifier("auth_code.error") }
            Button(action: model.changeEmail) { CopyText(Copy("txt.auth.change_email")).frame(maxWidth: .infinity) }
                .font(ComponentStyle.rounded(14, .semibold)).foregroundStyle(Color(white: 158 / 255))
                .accessibilityLabel(Copy("txt.auth.change_email").text).authSlot(715).accessibilityIdentifier("auth_code.act.change_email")
        }.disabled(model.busy).accessibilityIdentifier("auth_code")
    }
}
struct ReviewLoginScreen: View {
    @Bindable var model: AuthPresentation
    var body: some View {
        AuthCanvas {
            AuthLogo(width: 112).authSlot(95)
            VStack(spacing: 20) {
                CopyText(Copy("txt.auth.review_note")).font(ComponentStyle.rounded(18, .semibold)).frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("review_login.note")
                TextField("", text: $model.email, prompt: Text(verbatim: Copy("txt.auth.email_placeholder").text).foregroundColor(Color(white: 168 / 255))).keyboardType(.emailAddress).authField()
                    .accessibilityLabel(Copy("txt.auth.email_placeholder").text).accessibilityIdentifier("review_login.act.email")
                // オーナーの回答どおり、未入力の placeholder は空。
                SecureField("", text: $model.password).authField().accessibilityIdentifier("review_login.act.password")
            }.authSlot(220)
            if let error = model.error { AuthStatus(copy: error).authSlot(530, inset: 35) }
            AuthButton(copy: Copy("txt.auth.login")) { Task { await model.loginReview() } }
                .authSlot(620).accessibilityIdentifier("review_login.act.login")
        }.disabled(model.busy).accessibilityIdentifier("review_login")
    }
}
struct BlockedAccessScreen: View {
    let suspended: Bool
    let offline: Bool
    let logout: () async throws -> Void
    let withdraw: () -> Void
    @State private var model = BlockedPresentation()
    var body: some View {
        AccessStatusCanvas {
            Group {
                if suspended { CopyText(Copy("txt.access.suspended")).accessibilityIdentifier("blocked_access.st.suspended") }
                else { CopyText(Copy("txt.access.withdrawn")).accessibilityIdentifier("blocked_access.st.withdrawn") }
            }
            if let error = model.error { CopyText(error) }
        } actions: {
            VStack(spacing: 18) {
                AccessStatusButton(copy: Copy("txt.common.logout")) { model.askLogout(offline: offline) }
                    .accessibilityIdentifier("blocked_access.act.logout")
                if suspended {
                    Button(action: withdraw) {
                        HStack(spacing: 4) {
                            CopyText(Copy("txt.account.delete"))
                            Image(systemName: "arrow.right").accessibilityHidden(true)
                        }
                    }.buttonStyle(.plain).font(ComponentStyle.rounded(14, .semibold))
                        .accessibilityLabel(Copy("txt.account.delete").text).accessibilityIdentifier("blocked_access.act.withdraw")
                }
            }.disabled(model.busy)
        }.overlay {
            if model.confirmingLogout {
                ConfirmDialog(title: Copy("txt.settings.logout_confirm"), detail: Copy("txt.common.logout"),
                              yes: Copy("txt.common.logout"), no: Copy("txt.common.cancel"), destructive: true,
                              onConfirm: { Task { await model.confirmLogout(offline: offline, action: logout) } }, onCancel: model.cancelLogout)
            }
        }.accessibilityIdentifier("blocked_access")
    }
}

// この3状態だけに使う。共通の起動・お知らせの絵は変更しない。
private struct AccessStatusCanvas<Message: View, Actions: View>: View {
    @ViewBuilder let message: () -> Message
    @ViewBuilder let actions: () -> Actions
    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                ZStack(alignment: .top) {
                    Image("access-exit").resizable().scaledToFit()
                        .frame(width: 150, height: 180).padding(.top, 220).accessibilityHidden(true)
                    VStack(spacing: 12) { message() }
                        .font(ComponentStyle.rounded(14, .semibold)).multilineTextAlignment(.center)
                        .padding(.horizontal, 35).padding(.top, 440)
                    actions().padding(.horizontal, 25).padding(.top, 620)
                }.frame(width: geometry.size.width, height: max(852, geometry.size.height), alignment: .top)
            }.scrollIndicators(.hidden)
                .background(Color(red: 0, green: 175 / 255, blue: 107 / 255)).foregroundStyle(.white)
        }.ignoresSafeArea(.container).preferredColorScheme(.light).statusBarHidden()
    }
}
private struct AccessStatusButton: View {
    let copy: Copy
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            CopyText(copy).font(ComponentStyle.rounded(17, .semibold)).foregroundStyle(.black)
                .frame(maxWidth: .infinity)
        }.buttonStyle(.glassProminent).controlSize(.large)
            .tint(Color(red: 108 / 255, green: 209 / 255, blue: 169 / 255)).accessibilityLabel(copy.text)
    }
}
