import SwiftUI
import ImageIO

// ようこそ → メール → コード を1枚で動かす（オーナーの動画 design/mock/onboarding/video.mov）。
// 非常口の絵と題は画面をまたいで残り、ほかの部品が動画の順に入れ替わる。位置は 402×874 の画面で測った値。
// 上の部品は画面の上から、下の部品は画面の下から（キーボードが出たら、その上へ）置く。
struct AuthStage: View {
    @Bindable var model: AuthPresentation
    let review: () -> Void
    // 見本だけ：通信せずに次へ進む。
    var demo = false

    enum Phase: Equatable { case welcome, email, code }
    private var phase: Phase { model.screen == .email ? .email : model.screen == .code ? .code : .welcome }

    @State private var shown: Phase?
    @State private var keyboard: CGFloat = 0
    @State private var reveal: CGFloat = 0
    @State private var runner: CGFloat = 0
    @State private var entering: CGFloat = AuthStage.enteringOut
    @State private var welcomeTitle: CGFloat = 0
    @State private var welcomeLink = false
    @State private var welcomeNote = false
    @State private var welcomeButton: CGFloat = 0
    @State private var welcomeLeaving = false
    @State private var welcomeTitleGone = false
    @State private var leaving = false
    @State private var formTitle = false
    @State private var plane: CGFloat = 0
    @State private var emailLabel = false
    @State private var emailField = false
    @State private var character = false
    @State private var bubble = false
    @State private var codeTitle = false
    @State private var codeSub = false
    @State private var codeBoxes = false
    @State private var codeGauge = false
    @State private var success = false
    @State private var demoBusy = false
    @State private var demoSent = Date.now
    @FocusState private var emailFocused: Bool
    @Environment(\.videoCanvasScale) private var canvasScale
    @FocusState private var codeFocused: Bool

    static let unit: CGFloat = 1.388
    static let door = CGPoint(x: 45.7, y: 214.7)
    static let enteringOut: CGFloat = -0.7
    static let green = ExitSign.green

    private var busy: Bool { model.busy || demoBusy }
    private var verified: Bool { model.verified || success }

    // 背の低い画面では、動画の寸法の画面を縮めて収める（VideoCanvas）。
    var body: some View { canvas.videoCanvas() }
    @ViewBuilder private var canvas: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack(alignment: .topLeading) {
                Color.white
                titles
                ExitSign(unit: Self.unit, reveal: reveal, fadedPerson: true, runner: runner, entering: entering)
                    .offset(x: Self.door.x, y: Self.door.y)
                PaperPlane(progress: plane).offset(x: Self.door.x, y: Self.door.y)
                topButtons
                welcomeBottom(size)
                emailParts(size)
                codeParts(size)
            }.frame(width: size.width, height: size.height, alignment: .topLeading)
                .offset(x: leaving ? -size.width : 0).opacity(leaving ? 0 : 1)
        }
        .ignoresSafeArea().ignoresSafeArea(.keyboard).preferredColorScheme(.light).statusBarHidden()
        .foregroundStyle(.black)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            guard let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            let height = max(0, UIScreen.main.bounds.height - frame.minY)
            withAnimation(.easeOut(duration: 0.3)) { keyboard = height / canvasScale }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            withAnimation(.easeOut(duration: 0.3)) { keyboard = 0 }
        }
        .onAppear { move(to: phase) }
        .task { await AnimatedGIF.preload("auth-character") }
        .onChange(of: phase) { _, next in move(to: next) }
        .onChange(of: verified) { _, next in if next { celebrate() } }
        .modifier(OptionalIdentifier(identifier: phase == .welcome ? "welcome" : nil))
        .modifier(OptionalIdentifier(identifier: phase == .email ? "auth_email" : nil))
        .modifier(OptionalIdentifier(identifier: phase == .code ? "auth_code" : nil))
    }

    // MARK: 題

    private var titles: some View {
        ZStack(alignment: .topLeading) {
            CopyText(Copy("txt.auth.welcome_title")).font(OnboardingFont.dot(34)).fixedSize()
                .modifier(WipeDown(progress: welcomeTitle, distance: 6))
                .opacity(welcomeTitleGone ? 0 : 1)
                .offset(x: 37.1, y: 139.5).accessibilityIdentifier("welcome.title")
            CopyText(Copy(model.creating ? "txt.auth.create_account" : "txt.auth.login")).font(OnboardingFont.dot(30)).fixedSize()
                .modifier(Tracking(value: formTitle ? 0 : 10))
                .opacity(formTitle ? 1 : 0)
                .offset(x: 36.6, y: 140.4)
                .accessibilityIdentifier("auth_email.title")
                .accessibilityHidden(phase == .welcome)
        }
    }

    private var topButtons: some View {
        ZStack(alignment: .topLeading) {
            if phase == .welcome {
                Button(action: review) { CopyText(Copy("txt.auth.review_entry")) }
                    .font(OnboardingFont.intern(12)).foregroundStyle(.black.opacity(0.18))
                    .accessibilityLabel(Copy("txt.auth.review_entry").text).accessibilityIdentifier("welcome.act.review_entry")
                    .frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 24).padding(.top, 60)
                    .opacity(welcomeLink ? 1 : 0)
            }
            if phase == .email {
                backButton(action: model.back).accessibilityLabel(Copy("txt.common.back").text).accessibilityIdentifier("auth_email.act.back")
            }
            if phase == .code && !verified {
                backButton(action: model.changeEmail).accessibilityLabel(Copy("txt.auth.change_email").text).accessibilityIdentifier("auth_code.act.change_email")
            }
        }.disabled(busy)
    }
    private func backButton(action: @escaping () -> Void) -> some View {
        // 戻るはほかの画面（設定・安全）と同じ Liquid Glass の丸い chevron。
        Button(action: action) { Image(systemName: "chevron.left").font(.system(size: 22)).frame(width: 48, height: 48) }
            .buttonStyle(.plain).glassSurface(.regular.asButton(), in: .circle).foregroundStyle(.black)
            .offset(x: 23, y: 62)
    }

    // MARK: ようこそ

    private func welcomeBottom(_ size: CGSize) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { model.choose(create: false) } label: {
                HStack(spacing: 4) {
                    CopyText(Copy("txt.auth.have_account"))
                    Image(systemName: "arrow.right").font(.system(size: 12, weight: .medium)).accessibilityHidden(true)
                }.font(OnboardingFont.intern(15)).foregroundStyle(.black.opacity(0.65))
            }.buttonStyle(.plain).accessibilityLabel(Copy("txt.auth.have_account").text).accessibilityIdentifier("welcome.act.login")
                .padding(.leading, 6.8).opacity(welcomeLink ? 1 : 0).offset(y: welcomeLink ? 0 : -11)
            CopyText(Copy("txt.auth.invite_required")).font(OnboardingFont.intern(12)).foregroundStyle(.black.opacity(0.18))
                .padding(.leading, 6.8).padding(.top, 3).opacity(welcomeNote ? 1 : 0).offset(y: welcomeNote ? 0 : -4)
                .accessibilityIdentifier("welcome.note")
            Button { model.choose(create: true) } label: {
                CopyText(Copy("txt.auth.create_account")).font(.system(size: 18.3, weight: .medium)).foregroundStyle(Color(white: 34 / 255))
                    .frame(maxWidth: .infinity).frame(height: 55.4).background(Color(white: 241 / 255), in: .capsule)
            }.buttonStyle(.plain).accessibilityLabel(Copy("txt.auth.create_account").text).accessibilityIdentifier("welcome.act.create")
                .modifier(WipeDown(progress: welcomeButton, distance: 0)).padding(.top, 14)
        }
        .padding(.horizontal, 33).frame(width: size.width, alignment: .leading)
        .offset(y: size.height - 874 + 734.7 + (welcomeLeaving ? 110 : 0))
        .opacity(welcomeLeaving ? 0 : 1)
        .allowsHitTesting(phase == .welcome && !welcomeLeaving)
        .accessibilityHidden(phase != .welcome)
    }

    // MARK: メール

    private func emailParts(_ size: CGSize) -> some View {
        let fieldBottom = keyboard > 0 ? size.height - keyboard - 25 : size.height - 198.4
        return ZStack(alignment: .topLeading) {
            CharacterButton(shown: character, bubble: bubble, sending: busy && phase == .email) { send() }
                .offset(x: size.width - 402, y: size.height - 874)
                .opacity(keyboard > 0 ? 0 : 1)
                .allowsHitTesting(phase == .email && !busy)
            VStack(alignment: .leading, spacing: 0) {
                if let error = model.error, phase == .email {
                    CopyText(error).font(ComponentStyle.rounded(13)).foregroundStyle(.black.opacity(0.39))
                        .padding(.bottom, 10).accessibilityIdentifier("auth_email.error")
                } else if busy && phase == .email {
                    CopyText(Copy("txt.auth.sending")).font(ComponentStyle.rounded(13)).foregroundStyle(.black.opacity(0.39))
                        .padding(.bottom, 10).accessibilityIdentifier("auth_email.st.sending")
                }
                CopyText(Copy(model.creating ? "txt.auth.email_title_create" : "txt.auth.email_title_login"))
                    .font(ComponentStyle.rounded(17, .medium)).foregroundStyle(.black.opacity(0.45)).padding(.leading, 3.5)
                    .opacity(emailLabel ? 1 : 0)
                TextField("", text: $model.email, prompt: Text(verbatim: Copy("txt.auth.email_placeholder").text)
                    .font(ComponentStyle.rounded(19, .semibold)).foregroundColor(.black.opacity(0.2)))
                    .font(ComponentStyle.rounded(19, .semibold)).foregroundStyle(.black.opacity(0.85))
                    .keyboardType(.emailAddress).textContentType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .submitLabel(.send).onSubmit { send() }
                    .focused($emailFocused)
                    .padding(.horizontal, 16).frame(height: 55.4).background(Color(white: 242 / 255), in: .capsule)
                    .accessibilityLabel(Copy("txt.auth.email_placeholder").text).accessibilityIdentifier("auth_email.act.email")
                    .padding(.top, 18.1).opacity(emailField ? 1 : 0).offset(y: emailField ? 0 : (shown == .code ? 20 : -19.4))
            }
            .padding(.horizontal, 33.1).frame(width: size.width, height: fieldBottom, alignment: .bottomLeading)
            .disabled(busy || phase != .email)
        }
        .allowsHitTesting(phase == .email)
        .accessibilityHidden(phase != .email)
    }

    // MARK: コード

    private func codeParts(_ size: CGSize) -> some View {
        let boxesBottom = keyboard > 0 ? size.height - keyboard - 14 : size.height - 255.6
        return ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 0) {
                CopyText(Copy("txt.auth.code_title")).font(OnboardingFont.dot(28)).foregroundStyle(.black)
                    .padding(.leading, -0.6).opacity(codeTitle ? 1 : 0)
                CopyText(Copy("txt.auth.code_sent", String(AuthRules.codeDigits))).font(ComponentStyle.rounded(15, .medium)).foregroundStyle(.black.opacity(0.4))
                    .padding(.top, 18.7).accessibilityIdentifier("auth_code.sent").opacity(codeSub ? 1 : 0)
                CodeDigits(code: model.code, verified: verified, focused: $codeFocused) { value in edit(value) }
                    .padding(.top, 17).opacity(codeBoxes ? 1 : 0).scaleEffect(codeBoxes ? 1 : 0.6)
                    .accessibilityIdentifier("auth_code.act.code")
                if let error = model.error, phase == .code {
                    CopyText(error).font(ComponentStyle.rounded(13)).foregroundStyle(.black.opacity(0.39))
                        .padding(.top, 10).accessibilityIdentifier("auth_code.error").frame(height: 0, alignment: .top)
                }
            }
            .padding(.leading, 33.7).frame(width: size.width, height: boxesBottom, alignment: .bottomLeading)
            ResendGauge(active: phase == .code, remaining: { demo ? max(0, DeviceRules.codeResendInterval - Date.now.timeIntervalSince(demoSent)) : model.remainingTime }, busy: busy) {
                if demo { demoSent = .now; return }
                Task { await model.send() }
            }
            .opacity(codeGauge && !busy && !verified ? 1 : 0)
            .offset(x: 32, y: size.height - 874 + 682.9)
            if busy && !verified && phase == .code {
                RingSpinner().frame(width: 58.8, height: 58.8).accessibilityElement().accessibilityLabel(Copy("txt.auth.verifying").text)
                    .offset(x: size.width / 2 - 31.4, y: size.height - 874 + 730.9)
                    .accessibilityIdentifier("auth_code.st.verifying")
            }
            SuccessMark(shown: verified)
                .offset(x: size.width / 2 - 35.4, y: size.height - 874 + 687.5)
        }
        .allowsHitTesting(phase == .code)
        .accessibilityHidden(phase != .code)
    }

    // MARK: 動き（動画の時刻から）

    private func move(to next: Phase) {
        let previous = shown
        shown = next
        switch (previous, next) {
        case (nil, .welcome):
            enterWelcome(fresh: true)
        case (.code, .welcome):
            enterWelcome(fresh: verified || leaving)
        case (.welcome, .email):
            leaveWelcome()
            showEmail(at: 0)
        case (.code, .email):
            hideCode()
            showEmail(at: 0.1, fromCode: true)
        case (.email, .welcome):
            hideEmail(toCode: false)
            enterWelcome(fresh: false)
        case (.email, .code):
            hideEmail(toCode: true)
            showCode()
        case (nil, .email):
            settle(email: true)
        case (nil, .code), (.welcome, .code):
            settle(email: false)
        default: break
        }
    }

    // 起動の演出の白から（動画 2.5 秒が 0）。
    private func enterWelcome(fresh: Bool) {
        if fresh {
            var reset = Transaction(); reset.disablesAnimations = true
            withTransaction(reset) {
                leaving = false; welcomeLeaving = false; welcomeTitleGone = false; formTitle = false
                reveal = 0; welcomeTitle = 0; welcomeButton = 0; welcomeLink = false; welcomeNote = false
                runner = 0; entering = Self.enteringOut; plane = 0
                codeTitle = false; codeSub = false; codeBoxes = false; codeGauge = false; success = false
            }
            withAnimation(.easeOut(duration: 0.19).delay(0.31)) { welcomeTitle = 1 }
            withAnimation(.linear(duration: 0.33).delay(0.37)) { reveal = 1 }
            withAnimation(.easeOut(duration: 0.2).delay(0.54)) { welcomeLink = true }
            withAnimation(.easeOut(duration: 0.14).delay(0.6)) { welcomeNote = true }
            withAnimation(.easeOut(duration: 0.18).delay(0.6)) { welcomeButton = 1 }
        } else {
            // 戻る：メールへ進んだ動きを逆に、短く。
            withAnimation(.easeIn(duration: 0.14)) { formTitle = false }
            withAnimation(.easeOut(duration: 0.25).delay(0.1)) { runner = 0; entering = Self.enteringOut }
            withAnimation(.easeOut(duration: 0.14).delay(0.14)) { welcomeTitleGone = false }
            withAnimation(.easeOut(duration: 0.3).delay(0.1)) { welcomeLeaving = false }
        }
    }
    // 動画 5.86 秒（押した時）が 0。
    private func leaveWelcome() {
        withAnimation(.easeIn(duration: 0.3)) { welcomeLeaving = true }
        withAnimation(.easeIn(duration: 0.04).delay(0.14)) { welcomeTitleGone = true }
        withAnimation(.easeIn(duration: 0.22).delay(0.38)) { runner = -1.2 }
    }
    private func showEmail(at start: Double, fromCode: Bool = false) {
        if fromCode {
            withAnimation(.easeIn(duration: 0.2)) { entering = Self.enteringOut }
            var reset = Transaction(); reset.disablesAnimations = true
            withTransaction(reset) { plane = 0 }
        } else {
            withAnimation(.easeOut(duration: 0.14).delay(start + 0.4)) { formTitle = true }
        }
        withAnimation(.easeOut(duration: 0.52).delay(start + 0.58)) { plane = 1 }
        withAnimation(.easeOut(duration: 0.15).delay(start + 0.84)) { character = true }
        withAnimation(.easeOut(duration: 0.12).delay(start + 0.88)) { emailLabel = true }
        withAnimation(.easeOut(duration: 0.22).delay(start + 1.0)) { emailField = true }
        withAnimation(.easeOut(duration: 0.2).delay(start + 1.42)) { bubble = true }
    }
    // 動画 15.48 秒（送った時）が 0。
    private func hideEmail(toCode: Bool) {
        emailFocused = false
        withAnimation(.easeIn(duration: 0.06)) { bubble = false }
        withAnimation(.easeIn(duration: 0.2)) { character = false }
        withAnimation(.easeIn(duration: 0.12).delay(0.14)) { emailLabel = false }
        withAnimation(.easeIn(duration: 0.26).delay(0.3)) { emailField = false }
        if toCode {
            withAnimation(.easeIn(duration: 0.14).delay(0.5)) { plane = 2 }
        } else {
            withAnimation(.easeIn(duration: 0.2)) { plane = 0 }
        }
    }
    private func showCode() {
        success = false
        withAnimation(.easeOut(duration: 0.06).delay(0.47)) { codeTitle = true }
        withAnimation(.easeOut(duration: 0.12).delay(0.65)) { codeSub = true }
        withAnimation(.spring(duration: 0.22, bounce: 0.35).delay(0.9)) { codeBoxes = true }
        withAnimation(.easeOut(duration: 0.14).delay(1.24)) { entering = 0 }
        withAnimation(.easeOut(duration: 0.3).delay(1.67)) { codeGauge = true }
        demoSent = .now
    }
    private func hideCode() {
        codeFocused = false
        withAnimation(.easeIn(duration: 0.2)) { codeTitle = false; codeSub = false; codeBoxes = false; codeGauge = false }
    }
    // 途中から開いたとき（見本）。動きなしで並べる。
    private func settle(email: Bool) {
        reveal = 1; welcomeLeaving = true; welcomeTitleGone = true; formTitle = true; runner = -1.2
        if email {
            plane = 1; emailLabel = true; emailField = true; character = true; bubble = true
        } else {
            plane = 2; codeTitle = true; codeSub = true; codeBoxes = true; codeGauge = true; entering = 0
        }
    }
    // 確かめられた：印を見せて 0.94 秒後、全体が左へ抜ける（動画 21.64〜22.70 秒）。
    private func celebrate() {
        codeFocused = false
        Task {
            try? await Task.sleep(for: .milliseconds(940))
            withAnimation(.easeIn(duration: 0.12)) { leaving = true }
            if demo {
                try? await Task.sleep(for: .milliseconds(800))
                model.back()
            }
        }
    }

    private func send() {
        guard !busy else { return }
        emailFocused = false
        if demo {
            // 見本：送っている間の吹き出しを見せてから、コードへ進む。
            demoBusy = true
            Task { try? await Task.sleep(for: .seconds(1.6)); demoBusy = false; model.screen = .code }
            return
        }
        Task { await model.send() }
    }
    private func edit(_ value: String) {
        guard !demo else {
            model.code = String(value.filter { $0.isASCII && $0.isNumber }.prefix(AuthRules.codeDigits))
            guard model.code.count == AuthRules.codeDigits else { return }
            codeFocused = false
            demoBusy = true
            Task {
                try? await Task.sleep(for: .seconds(2))
                demoBusy = false
                success = true
            }
            return
        }
        Task { await model.editCode(value) }
    }
}

// 上から下へ現れる（動画の題とボタン）。distance だけ上から降りてくる。
struct WipeDown: ViewModifier, @preconcurrency Animatable {
    var progress: CGFloat
    var distance: CGFloat
    var animatableData: CGFloat { get { progress } set { progress = newValue } }
    func body(content: Content) -> some View {
        content.mask(alignment: .top) { Rectangle().scaleEffect(x: 1, y: progress, anchor: .top) }
            .offset(y: -distance * (1 - progress))
    }
}
struct Tracking: ViewModifier, @preconcurrency Animatable {
    var value: CGFloat
    var animatableData: CGFloat { get { value } set { value = newValue } }
    func body(content: Content) -> some View { content.tracking(value) }
}

// 紙飛行機（superassets/letter.svg）。0：ドアの中、1：ドアの右、2：下へ落ちて消える。
// ドアの左の端から、少し傾いて出てきて、水平になる（動画 6.44〜6.96 秒）。
struct PaperPlane: View, @preconcurrency Animatable {
    var progress: CGFloat
    var animatableData: CGFloat { get { progress } set { progress = newValue } }
    private static let body = SVGPath.path("M3.75378 28.0855L31.2485 16.939V4.50484C31.2485 3.06052 32.7326 2.0924 34.0545 2.67441L91.9141 28.1499C93.7493 28.958 93.3861 31.6632 91.4028 31.9585L30.0432 41.0972C28.8346 41.2772 27.7485 40.3409 27.7485 39.119V31.939H4.50519C2.30829 31.939 1.71782 28.9109 3.75378 28.0855Z")
    private static let lines = SVGPath.path("M31.2485 16.939L3.75378 28.0855C1.71782 28.9109 2.30829 31.939 4.50519 31.939H27.7485M31.2485 16.939L82.0287 27.6102C84.373 28.1028 84.0267 31.5508 81.6312 31.5674L27.7485 31.939M31.2485 16.939V4.50484C31.2485 3.06052 32.7326 2.0924 34.0545 2.67441L91.9141 28.1499C93.7493 28.958 93.3861 31.6632 91.4028 31.9585L30.0432 41.0972C28.8346 41.2772 27.7485 40.3409 27.7485 39.119V31.939M84.2485 29.439L89.7485 29.939")
    // ドアの左上からの位置（動画：画面の (138.2, 281.3)）。
    private static let rest = CGPoint(x: 92.5, y: 66.6)
    private static let start = CGPoint(x: -50, y: 59.6)
    var body: some View {
        let door = CGSize(width: ExitSign.door.width * AuthStage.unit, height: ExitSign.door.height * AuthStage.unit)
        Canvas { context, _ in
            guard progress > 0.001 else { return }
            let p = min(progress, 1)
            let drop = max(0, progress - 1)
            var context = context
            context.opacity = 1 - drop
            context.clip(to: Path(CGRect(x: 0, y: -200, width: 600, height: 600)))
            context.translateBy(x: Self.start.x + (Self.rest.x - Self.start.x) * p, y: Self.start.y + (Self.rest.y - Self.start.y) * p + 20 * drop)
            context.translateBy(x: 48, y: 22)
            context.rotate(by: .degrees(18 * (1 - p)))
            context.translateBy(x: -48, y: -22)
            context.fill(Self.body, with: .color(.white))
            context.stroke(Self.lines, with: .color(.black.opacity(0.3)), lineWidth: 5)
        }
        .frame(width: 400, height: 200)
        .frame(width: door.width, height: door.height, alignment: .topLeading)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

// メールの画面のキャラクター（superassets/onboarding.gif）と吹き出し。押すとコードを送る。
struct CharacterButton: View {
    let shown: Bool
    let bubble: Bool
    let sending: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topLeading) {
                Group { if shown { AnimatedGIF(name: "auth-character") } }
                    // 最後のこまで手と頭が上へ出るので、素材の上に余白を足した（元の素材の上を切りすぎていた）。
                    .frame(width: 280.6, height: 188.7)
                    .offset(x: 127.7, y: 700.7)
                    .offset(x: shown ? 0 : 140, y: shown ? 0 : 140)
                SpeechBubble(copy: Copy("txt.auth.touch_to_send"), sending: sending)
                    .offset(x: 93.6, y: 730.1)
                    .opacity(bubble ? 1 : 0).scaleEffect(bubble ? 1 : 0.9, anchor: .bottomTrailing)
            }.frame(width: 402, height: 874, alignment: .topLeading)
                .contentShape(Rectangle().size(width: 308.4, height: 145.9).offset(x: 93.6, y: 728.1))
        }.buttonStyle(.plain).allowsHitTesting(shown && !sending)
            .accessibilityLabel(Copy("txt.auth.send_code").text).accessibilityIdentifier("auth_email.act.send")
    }
}
// 吹き出しは既存の CurvedBubble を左右に返して、尾を右下にする（動画のとおり）。
// 送っている間は、文字の代わりに「…」の印（PIN の preview の空のときと同じ大きさ・余白）が動く。
struct SpeechBubble: View {
    let copy: Copy
    var sending = false
    static let blue = Color(red: 67 / 255, green: 163 / 255, blue: 1)
    var body: some View {
        CurvedBubble(color: Self.blue) {
            Group {
                if sending {
                    TypingDots(color: .white, animated: true).transition(.opacity)
                } else {
                    CopyText(copy).font(.system(size: 17, weight: .medium)).foregroundStyle(.white.opacity(0.95))
                        .lineLimit(1).fixedSize().padding(.vertical, 1.5).transition(.opacity)
                }
            }.scaleEffect(x: -1)
        }.scaleEffect(x: -1)
            // 尾（右下）の位置を変えないよう、右の端を揃える。左右の余白は既存の吹き出しのまま。
            .frame(width: 223.3, alignment: .trailing)
            .animation(.smooth(duration: 0.3), value: sending)
    }
}

// GIF をこまごとに読む（全部のこまを一度に持たない）。
struct AnimatedGIF: View {
    let name: String
    private static var sources: [String: CGImageSource] = [:]
    // 動きの途中で読むと引っかかるので、先に読んでおく。
    static func preload(_ name: String) async {
        guard sources[name] == nil else { return }
        let data = await Task.detached(priority: .userInitiated) { NSDataAsset(name: name)?.data }.value
        guard let data, sources[name] == nil, let source = CGImageSourceCreateWithData(data as CFData, nil) else { return }
        sources[name] = source
    }
    private var source: CGImageSource? {
        if let source = Self.sources[name] { return source }
        guard let data = NSDataAsset(name: name)?.data, let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        Self.sources[name] = source
        return source
    }
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.04)) { timeline in
            if let source = source {
                let count = CGImageSourceGetCount(source)
                let index = Int(timeline.date.timeIntervalSinceReferenceDate / 0.04) % max(1, count)
                if let image = CGImageSourceCreateImageAtIndex(source, index, nil) {
                    Image(decorative: image, scale: 3).resizable()
                }
            }
        }.accessibilityHidden(true)
    }
}

// 6桁の欄。数字は上から入れ替わる。そろって確かめられたら、左から緑になる。
struct CodeDigits: View {
    let code: String
    let verified: Bool
    var focused: FocusState<Bool>.Binding
    let edit: (String) -> Void
    var body: some View {
        let digits = Array(code)
        ZStack(alignment: .leading) {
            HStack(spacing: 0) {
                ForEach(0..<AuthRules.codeDigits, id: \.self) { index in
                    let digit = index < digits.count ? String(digits[index]) : "0"
                    ZStack {
                        Text(verbatim: digit).id(digit + "\(index < digits.count)")
                            .font(ComponentStyle.rounded(38, .semibold)).offset(y: 1.2)
                            .foregroundStyle(verified ? AuthStage.green : Color.black)
                            .transition(.asymmetric(insertion: .move(edge: .top).combined(with: .opacity), removal: .move(edge: .bottom).combined(with: .opacity)))
                    }
                    .frame(width: 47.4, height: 55.4).clipped()
                    .background(Color(white: 243 / 255), in: .rect(cornerRadius: 12, style: .continuous))
                    .keyframeAnimator(initialValue: CGFloat(1), trigger: verified) { view, scale in view.scaleEffect(scale) } keyframes: { _ in
                        KeyframeTrack {
                            LinearKeyframe(1, duration: 0.04 + Double(index) * 0.045)
                            CubicKeyframe(1.18, duration: 0.08)
                            CubicKeyframe(1, duration: 0.12)
                        }
                    }
                    .animation(.easeOut(duration: 0.08).delay(verified ? 0.04 + Double(index) * 0.045 : 0), value: verified)
                    .padding(.trailing, index == AuthRules.codeDigits - 1 ? 0 : index == AuthRules.codeDigits / 2 - 1 ? 21.6 : 7.3)
                }
            }
            .animation(.easeOut(duration: 0.18), value: code)
            .accessibilityHidden(true)
            TextField("", text: Binding(get: { code }, set: edit)).keyboardType(.numberPad).textContentType(.oneTimeCode)
                .focused(focused).foregroundStyle(.clear).tint(.clear).opacity(0.025).frame(width: 336)
                .accessibilityLabel(Copy("txt.auth.code_sent", String(AuthRules.codeDigits)).text)
        }.contentShape(.rect).onTapGesture { focused.wrappedValue = true }
    }
}

// 再送までのゲージ（招待の QR と同じ TickGauge の緑）が時間と一緒に減り、下の文が「あと何秒」を数える。
// 60秒たったら、文が青い押せる「メッセージを再送信」に変わる。
struct ResendGauge: View {
    let active: Bool
    let remaining: () -> TimeInterval
    let busy: Bool
    let resend: () -> Void
    @State private var timerPaused = false
    var body: some View {
        // ほかの認証段階と再送できる状態では、時間の更新だけ休める。
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !active || timerPaused)) { _ in
            let left = remaining()
            let ready = left <= 0
            VStack(alignment: .leading, spacing: 8) {
                TickGauge(fraction: left / DeviceRules.codeResendInterval, ink: AuthStage.green, width: 327.7)
                ZStack(alignment: .leading) {
                    if ready {
                        Button(action: resend) { CopyText(Copy("txt.auth.resend")) }
                            .buttonStyle(.plain).foregroundStyle(Color(red: 0, green: 122 / 255, blue: 1))
                            .disabled(busy).accessibilityIdentifier("auth_code.act.resend")
                            .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity))
                    } else {
                        CopyText(Copy("txt.auth.resend_wait", String(Int(ceil(left))))).foregroundStyle(.black.opacity(0.35))
                            .contentTransition(.numericText(countsDown: true))
                            .accessibilityIdentifier("auth_code.resend_wait")
                            .transition(.asymmetric(insertion: .opacity, removal: .move(edge: .top).combined(with: .opacity)))
                    }
                }.font(ComponentStyle.rounded(15, .medium)).padding(.leading, 4).frame(height: 20, alignment: .leading).clipped()
                    .animation(.smooth(duration: 0.35), value: ready)
                    .animation(.smooth(duration: 0.25), value: Int(ceil(left)))
            }.onChange(of: ready, initial: true) { _, value in timerPaused = value }
        }
    }
}

// 確かめられた印：円とチェックが描かれ、下に文字が出る。
struct SuccessMark: View {
    let shown: Bool
    private static let check = SVGPath.path("M41.9502 20.3486C41.0789 19.5654 39.7376 19.6369 38.9541 20.5078L25.9053 35.0205L19.9688 28.417C19.1853 27.5456 17.8432 27.4745 16.9717 28.2578C16.1003 29.0413 16.029 30.3834 16.8125 31.2549L24.3281 39.6133C24.7306 40.0608 25.3044 40.3174 25.9062 40.3174C26.5079 40.3172 27.0811 40.0607 27.4834 39.6133L42.1094 23.3457C42.8927 22.4743 42.8214 21.1321 41.9502 20.3486Z")
    var body: some View {
        VStack(spacing: 20.6) {
            ZStack {
                Circle().trim(from: 0, to: shown ? 1 : 0).rotation(.degrees(-90))
                    .stroke(AuthStage.green, style: StrokeStyle(lineWidth: 4.3, lineCap: .round)).padding(2.15)
                Self.check.scale(70.8 / 58, anchor: .topLeading).fill(AuthStage.green)
                    .mask(alignment: .leading) { Rectangle().frame(width: shown ? 70.8 : 0) }
            }.frame(width: 70.8, height: 70.8)
                .animation(.easeOut(duration: 0.12), value: shown)
            CopyText(Copy("txt.auth.verified")).font(OnboardingFont.intern(17)).foregroundStyle(AuthStage.green)
                .fixedSize().frame(width: 70.8)
                .opacity(shown ? 1 : 0).animation(.easeOut(duration: 0.08), value: shown)
        }.frame(width: 70.8, alignment: .top).accessibilityHidden(!shown)
            .accessibilityIdentifier("auth_code.st.verified")
    }
}

// 確かめている間の輪（動画 20.4〜21.4 秒）：薄い輪の上を、濃い弧が回る。
struct RingSpinner: View {
    var body: some View {
        TimelineView(.animation) { timeline in
            let turn = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1)
            ZStack {
                Circle().stroke(Color(white: 238 / 255), lineWidth: 5)
                Circle().trim(from: 0, to: 0.28).stroke(Color(white: 165 / 255), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(turn * 360))
            }.padding(2.5)
        }.accessibilityHidden(true)
    }
}
