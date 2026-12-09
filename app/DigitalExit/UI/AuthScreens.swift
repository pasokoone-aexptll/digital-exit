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
            .glassButton(prominent: true).tint(tint).controlSize(.large).accessibilityLabel(copy.text)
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
            // 通知が空のときの動き：人がドアの中へ素早く入り、少し行き過ぎて戻る。1回だけ（オーナーの指示 2026-12-08）。
            // 人はドアの形で切る（ドアの左の端は少しずつ見えるようにする。mock 7「通知(まだ何もない時)」）。
            ZStack(alignment: .topLeading) {
                Image("auth-person").resizable().frame(width: vectorWidth, height: vectorHeight)
                    .transformEffect(CGAffineTransform(a: -0.606944 * boxWidth / vectorWidth,
                        b: -0.357944 * boxHeight / vectorWidth, c: -0.393056 * boxWidth / vectorHeight,
                        d: 0.642056 * boxHeight / vectorHeight, tx: boxWidth, ty: 0.357944 * boxHeight))
                    .offset(x: animated && !entered ? ExitArtwork.start.width * width / 264 : 0,
                            y: animated && !entered ? ExitArtwork.start.height * width / 264 : 0)
                    .opacity(animated && !entered ? 0 : 1)
            }.frame(width: width, height: height, alignment: .topLeading)
                .mask(alignment: .topLeading) {
                    if animated {
                        // ドアの四角（exit.svg の 0…76.3954 × 0…113.536）。
                        LinearGradient(stops: [.init(color: .white.opacity(0), location: 0), .init(color: .white, location: 0.3), .init(color: .white, location: 1)], startPoint: .leading, endPoint: .trailing)
                            .frame(width: width * 0.7451 * 76.3954 / 196.716, height: height * 0.9815 * 113.536 / 311.072)
                            .offset(x: width * 0.2549, y: height * 0.0185)
                    } else { Color.white }
                }
        }.frame(width: width, height: height, alignment: .topLeading)
            // 左に絵の幅の 1/6 をあけて、全体の釣り合いをとる（どこで使っても同じ。1/3 は多すぎたので半分に。オーナーの指示 2026-12-08）。
            .padding(.leading, width / 6).accessibilityHidden(true)
            .onAppear {
                guard animated, !entered else { return }
                withAnimation(.spring(duration: 0.42, bounce: 0.45).delay(0.15)) { entered = true }
            }
    }
    @State private var entered = false
    private static let start = CGSize(width: -55.584969, height: -27.304834)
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
                // 演出の始まり（何もない）と、終わりの手前（絵が出そろった）のこま。
                SplashFrame(reveal: done ? 1 : 0)
                    .overlay { if done { Color.clear.accessibilityIdentifier("launch.st.done") } else { Color.clear.accessibilityIdentifier("launch.st.playing") } }
            }
        }.accessibilityIdentifier("launch")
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
        }.glassButton(prominent: true).controlSize(.large)
            .tint(Color(red: 108 / 255, green: 209 / 255, blue: 169 / 255)).accessibilityLabel(copy.text)
    }
}
