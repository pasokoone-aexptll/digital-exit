import SwiftUI

// 同意・招待を受け取る・初期設定・完了・退会の画面（オーナーの動画 design/mock/onboarding/video.mov の 23〜57 秒）。
// 位置は 402×874 の画面で測った値。上の部品は画面の上から、下の部品は画面の下から置く。
// 字の大きさ・色・書体だけ Figma から取った。

enum SetupStyle {
    static let blue = Color(red: 53 / 255, green: 140 / 255, blue: 1)
    static let field = Color(white: 243 / 255)
    static let ring = Color(white: 239 / 255)
    // 下からの位置（402×874 の画面の y を、いまの画面の高さへ）。
    static func bottom(_ y: CGFloat, _ size: CGSize) -> CGFloat { size.height - 874 + y }
}

// 見出しの下の説明（Intern 15、黒の 46%）。
struct SetupNote: View {
    let copy: Copy
    var body: some View {
        CopyText(copy).font(OnboardingFont.intern(15)).foregroundStyle(.black.opacity(0.46))
            .lineSpacing(1.5).fixedSize(horizontal: false, vertical: true)
    }
}
// 誤りや状態の小さな字。
struct SetupStatus: View {
    let copy: Copy
    var color: Color = .black.opacity(0.39)
    var body: some View {
        CopyText(copy).font(OnboardingFont.intern(13)).foregroundStyle(color).fixedSize(horizontal: false, vertical: true)
    }
}
// 下の帯のボタン（「次へ →」）。色を付けない透明な Liquid Glass に黒い字（オーナーの答え 2026-12-09）。
// color は字の色（退会の確かめでは赤）。押せないときは字を薄く。
struct ArrowButton: View {
    let copy: Copy
    var color: Color = .black
    var busy = false
    var enabled = true
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                CopyText(copy)
                Image(systemName: "arrow.right").font(.system(size: 15, weight: .regular)).accessibilityHidden(true)
                Spacer(minLength: 0)
                if busy { ProgressView().tint(color).padding(.trailing, 22) }
            }.font(OnboardingFont.intern(20)).foregroundStyle(color.opacity(enabled ? 0.85 : 0.45))
                .padding(.leading, 26).frame(height: 55.9).frame(maxWidth: .infinity).contentShape(.capsule)
        }.buttonStyle(.plain)
            .glassSurface((enabled ? GlassStyle.regular.interactive() : GlassStyle.regular).asButton(), in: .capsule)
            .disabled(!enabled).accessibilityLabel(copy.text)
            .animation(.smooth(duration: 0.25), value: enabled)
    }
}
// 灰色の小さな字のボタン（別のアカウント・削除・取り消し）。
struct SetupLink: View {
    let copy: Copy
    var light = false
    let action: () -> Void
    var body: some View {
        Button(action: action) { CopyText(copy) }.buttonStyle(.plain)
            .font(OnboardingFont.intern(13)).foregroundStyle(light ? .white.opacity(0.5) : .black.opacity(0.3))
            .accessibilityLabel(copy.text)
    }
}

struct OnboardingScreens: View {
    @Bindable var model: OnboardingPresentation
    private var group: String {
        switch model.router.destination {
        case .setup_name, .setup_avatar, .setup_icon: "setup"
        default: "\(model.router.destination)"
        }
    }
    var body: some View {
        ZStack {
            switch model.router.destination {
            case .consent: ConsentScreen(model: model).transition(AccountRootView.slide)
            case .invite_scan: InviteScanScreen(model: model).transition(AccountRootView.slide)
            case .setup_name, .setup_avatar, .setup_icon: SetupStage(model: model, step: SetupStage.Step(model.router.destination)).transition(AccountRootView.slide)
            case .welcome_done: WelcomeDoneScreen(model: model).transition(AccountRootView.slide)
            default: EmptyView()
            }
        }
        // 名前・写真・アイコンは1枚の中で入れ替わる。それ以外の画面は右から入る。
        .animation(AccountRootView.slideMotion, value: group)
        .overlay(alignment: .top) {
            if model.router.stateKey == "st.offline" {
                Toast(copy: Copy("txt.common.offline_read"), retry: { Task { await model.router.refresh() } }).padding(.top, 60)
            }
        }
        .fullScreenCover(isPresented: $model.withdrawVisible) {
            WithdrawScreen(model: model, cancel: { model.withdrawVisible = false })
        }
        .overlay {
            if model.confirmingLogout {
                ConfirmDialog(title: Copy("txt.settings.logout_confirm"), detail: Copy("txt.common.logout"),
                    yes: Copy("txt.common.logout"), destructive: true,
                    onConfirm: { Task { await model.confirmLogout() } }, onCancel: { model.confirmingLogout = false })
            }
        }
    }
}

// MARK: 同意（動画にない。動画と同じ形：左上の見出し、灰色の欄、黒い帯のボタン）

struct ConsentScreen: View {
    @Bindable var model: OnboardingPresentation
    @Environment(\.openURL) private var openURL
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                CopyText(Copy("txt.consent.title")).font(OnboardingFont.dot(30)).padding(.leading, 3.5)
                    .padding(.top, 140.4).accessibilityIdentifier("consent.title")
                SetupNote(copy: Copy("txt.consent.age_private")).padding(.top, 18).padding(.leading, 3.5)
                    .accessibilityIdentifier("consent.age_private")
                VStack(spacing: 0) {
                    ageRow("under13", Copy("txt.consent.age_under13")).accessibilityIdentifier("consent.age.act.under13")
                    Divider().padding(.horizontal, 20)
                    ageRow("13_17", Copy("txt.consent.age_13_17")).accessibilityIdentifier("consent.age.act.13_17")
                    Divider().padding(.horizontal, 20)
                    ageRow("18_plus", Copy("txt.consent.age_18_plus")).accessibilityIdentifier("consent.age.act.18_plus")
                }.background(SetupStyle.field, in: .rect(cornerRadius: 27.7)).padding(.top, 24)
                if model.age == "under13" {
                    SetupStatus(copy: Copy("txt.consent.under13_blocked"), color: .red).padding(.top, 12).padding(.leading, 6.8)
                        .accessibilityIdentifier("consent.age.st.under13")
                }
                SetupNote(copy: Copy("txt.consent.meetup_notice")).padding(.top, 22).padding(.leading, 3.5)
                    .accessibilityIdentifier("consent.meetup_notice")
                LoadContent(state: model.policy, retry: { Task { await model.loadPolicy() } }) { policy in
                    VStack(spacing: 0) {
                        policyLink(Copy("txt.consent.read_terms"), url: policy["terms_url"].string).accessibilityIdentifier("consent.act.terms")
                        Divider().padding(.horizontal, 20)
                        policyLink(Copy("txt.consent.read_privacy"), url: policy["privacy_url"].string).accessibilityIdentifier("consent.act.privacy")
                    }.background(SetupStyle.field, in: .rect(cornerRadius: 27.7))
                }.padding(.top, 22)
                VStack(spacing: 0) {
                    consentCheck(Copy("txt.consent.agree_label"), selected: model.agreed, action: model.toggleAgreement)
                        .accessibilityLabel(Copy("txt.consent.agree_label").text).accessibilityIdentifier("consent.act.agree_switch")
                    if model.age == "13_17" {
                        Divider().padding(.horizontal, 20)
                        consentCheck(Copy("txt.consent.guardian"), selected: model.guardian, action: model.toggleGuardian)
                            .accessibilityLabel(Copy("txt.consent.guardian").text).accessibilityIdentifier("consent.guardian.act.check")
                    }
                }.background(SetupStyle.field, in: .rect(cornerRadius: 27.7)).padding(.top, 14)
                if let error = model.error { SetupStatus(copy: error).padding(.top, 12).padding(.leading, 6.8) }
                ArrowButton(copy: Copy(model.busy ? "txt.common.saving" : "txt.consent.next"), busy: model.busy, enabled: model.canConsent || model.busy) {
                    Task { await model.acceptConsent() }
                }
                    .accessibilityIdentifier("consent.act.next").padding(.top, 26)
                HStack {
                    Button { Task { await model.decline() } } label: {
                        CopyText(Copy(model.member ? "txt.consent.decline_member" : "txt.consent.decline_unregistered"))
                    }.buttonStyle(.plain).font(OnboardingFont.intern(15)).foregroundStyle(.black.opacity(0.46))
                        .accessibilityIdentifier("consent.act.decline")
                    Spacer()
                    if model.member {
                        Button { model.confirmingLogout = true } label: { CopyText(Copy("txt.common.logout")) }
                            .buttonStyle(.plain).font(OnboardingFont.intern(15)).foregroundStyle(.black.opacity(0.46))
                            .accessibilityLabel(Copy("txt.common.logout").text).accessibilityIdentifier("consent.act.logout")
                    }
                }.padding(.horizontal, 6.8).padding(.top, 20).padding(.bottom, 50)
            }.padding(.horizontal, 33.1).disabled(model.busy)
        }.scrollIndicators(.hidden)
            .background(Color.white).foregroundStyle(.black).ignoresSafeArea(.container, edges: .top)
            .preferredColorScheme(.light).statusBarHidden()
            .overlay {
                if model.busy {
                    Color.black.opacity(0.3).ignoresSafeArea().contentShape(Rectangle())
                        .accessibilityIdentifier("consent.st.saving")
                }
            }.accessibilityIdentifier("consent")
    }
    private func consentCheck(_ copy: Copy, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 12) {
                CopyText(copy).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                CheckBox(checked: selected)
            }.font(OnboardingFont.intern(15)).foregroundStyle(.black.opacity(0.8))
                .padding(.horizontal, 22).padding(.vertical, 15).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(copy.text)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
    func ageRow(_ value: String, _ copy: Copy) -> some View {
        Button { model.selectAge(value) } label: {
            HStack {
                CopyText(copy); Spacer()
                if model.age == value {
                    Image(systemName: "checkmark").font(.system(size: 16, weight: .semibold)).foregroundStyle(AuthStage.green)
                }
            }.font(OnboardingFont.intern(18)).foregroundStyle(.black.opacity(0.8))
                .padding(.horizontal, 22).frame(height: 52).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(copy.text).disabled(model.busy)
    }
    func policyLink(_ copy: Copy, url: String?) -> some View {
        Button { if let url = url.flatMap(URL.init(string:)) { openURL(url) } } label: {
            HStack {
                CopyText(copy); Spacer()
                Image(systemName: "arrow.up.right").font(.system(size: 14, weight: .medium)).accessibilityHidden(true)
            }.font(OnboardingFont.intern(17)).foregroundStyle(.black.opacity(0.6))
                .padding(.horizontal, 22).frame(height: 52).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(copy.text)
    }
}

// 押せると分かる四角。押すと緑に塗られ、白いチェックが描かれる。
struct CheckBox: View {
    let checked: Bool
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous).fill(checked ? AuthStage.green : .white)
            RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(checked ? AuthStage.green : Color(white: 0.75), lineWidth: 2)
            Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                .scaleEffect(checked ? 1 : 0.4).opacity(checked ? 1 : 0)
        }.frame(width: 26, height: 26)
            .animation(.spring(duration: 0.25, bounce: 0.4), value: checked).accessibilityHidden(true)
    }
}

// MARK: 招待を受け取る（説明 → カメラ → 問い合わせ）

struct InviteScanScreen: View {
    @Bindable var model: OnboardingPresentation
    // 見本だけ：カメラを使わない。最初からカメラの画面を出す。
    var sample = false
    var sampleCamera = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var introShown = false
    @State private var expanding = false
    @State private var camera = false
    @State private var cameraContent = false
    @State private var frameOpen = false
    @State private var locked = false
    @State private var cameraLeaving = false
    @State private var checking = false

    private var scanning: Bool { model.inviteState == .scanning }

    // 背の低い画面では、動画の寸法の画面を縮めて収める（VideoCanvas）。
    var body: some View { canvas.videoCanvas() }
    @ViewBuilder private var canvas: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack(alignment: .topLeading) {
                Color.white
                if !camera { intro(size) }
                if expanding && !camera {
                    RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color(red: 18 / 255, green: 27 / 255, blue: 45 / 255))
                        .frame(width: size.width, height: size.height).ignoresSafeArea()
                        .transition(.asymmetric(insertion: .modifier(active: ExpandFrom(size: size), identity: ExpandFrom(size: size, done: true)), removal: .opacity))
                }
                if camera && !cameraLeaving { cameraLayer(size).transition(.asymmetric(insertion: .opacity, removal: .move(edge: .leading))) }
                if checking { InviteChecking(model: model, size: size).transition(.opacity) }
            }.frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .ignoresSafeArea().ignoresSafeArea(.keyboard).preferredColorScheme(camera && !cameraLeaving ? .dark : .light).statusBarHidden()
        .foregroundStyle(.black)
        .onAppear { start() }
        .onChange(of: model.inviteState) { _, next in move(to: next) }
        .onChange(of: scenePhase) { _, next in if next == .active && !sample { model.cameraDenied = false } }
        .modifier(OptionalIdentifier(identifier: scanning && !checking ? "invite_scan" : nil))
        .modifier(OptionalIdentifier(identifier: scanning && !checking ? nil : "invite_checking"))
    }

    private func intro(_ size: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            CopyText(Copy("txt.invite.scan_title")).font(OnboardingFont.dot(30)).fixedSize()
                .offset(x: 28.6, y: 136.4).accessibilityIdentifier("invite_scan.title")
            Image("onboarding-kotatsu").resizable().frame(width: 356.5, height: 408.3)
                .offset(x: 0, y: SetupStyle.bottom(355, size)).accessibilityHidden(true)
            Button(action: openCamera) {
                CopyText(Copy("txt.invite.scan_button")).font(OnboardingFont.intern(20)).foregroundStyle(.black.opacity(0.85))
                    .frame(maxWidth: .infinity).frame(height: 56).contentShape(.capsule)
            }.buttonStyle(.plain).glassSurface(.regular.interactive().asButton(), in: .capsule).accessibilityLabel(Copy("txt.invite.scan_button").text).accessibilityIdentifier("invite_scan.act.open_camera")
                .padding(.horizontal, 33.1).frame(width: size.width).offset(y: SetupStyle.bottom(784, size))
                .opacity(expanding ? 0 : 1)
            SetupLink(copy: Copy("txt.common.other_account")) { model.confirmingLogout = true }
                .frame(width: size.width).offset(y: SetupStyle.bottom(852, size) - 8).accessibilityIdentifier("invite_scan.act.logout")
        }
        .opacity(introShown ? 1 : 0)
    }

    private func cameraLayer(_ size: CGSize) -> some View {
        let center = CGPoint(x: size.width / 2, y: 490)
        let side: CGFloat = locked ? 290 : frameOpen ? 308 : 122
        return ZStack(alignment: .topLeading) {
            Color.black
            if !sample && !model.cameraDenied {
                InviteCamera(scanned: { code in
                    Task { await model.scan(code) }
                }, denied: { model.cameraDenied = true })
                .opacity(cameraContent ? 1 : 0)
            }
            VStack(spacing: 20) {
                CopyText(Copy("txt.invite.scan_button")).font(OnboardingFont.intern(26, .medium)).tracking(-1.3).foregroundStyle(.white)
                CopyText(Copy("txt.invite.scan_guide")).font(OnboardingFont.intern(17, .medium)).foregroundStyle(.white.opacity(0.59)).lineSpacing(2)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("invite_scan.guide")
            }.padding(.horizontal, 33).frame(width: size.width).offset(y: 150)
                .opacity(cameraContent ? 1 : 0)
            ScanCorners().fill(.white).frame(width: side, height: side)
                .position(center).opacity(cameraContent ? 1 : 0)
                .accessibilityIdentifier("invite_scan.camera")
            VStack(spacing: 8) {
                if model.cameraDenied { SetupStatus(copy: Copy("txt.invite.camera_denied"), color: .white.opacity(0.7)).accessibilityIdentifier("invite_scan.st.camera_denied") }
                if model.notInvite { SetupStatus(copy: Copy("txt.invite.not_invite"), color: .white.opacity(0.7)).accessibilityIdentifier("invite_scan.st.not_invite") }
                if let error = model.error { SetupStatus(copy: error, color: .white.opacity(0.7)) }
            }.multilineTextAlignment(.center).padding(.horizontal, 40).frame(width: size.width).offset(y: center.y + 175)
            SetupLink(copy: Copy("txt.common.other_account"), light: true) { model.confirmingLogout = true }
                .frame(width: size.width).offset(y: SetupStyle.bottom(852, size) - 8).opacity(cameraContent ? 1 : 0)
                .accessibilityIdentifier("invite_scan.act.logout")
        }.frame(width: size.width, height: size.height)
    }

    private func start() {
        switch model.inviteState {
        case .scanning:
            if sample && sampleCamera { camera = true; cameraContent = true; frameOpen = true; return }
            withAnimation(.easeOut(duration: 0.3)) { introShown = true }
        default:
            introShown = true; camera = true; cameraLeaving = true; checking = true
        }
    }
    // 青いボタンが画面いっぱいの紺に広がり、黒のカメラへ（動画 25.2〜26.6 秒）。
    private func openCamera() {
        guard !expanding else { return }
        withAnimation(.easeInOut(duration: 0.3)) { expanding = true }
        Task {
            try? await Task.sleep(for: .milliseconds(320))
            withAnimation(.easeOut(duration: 0.25)) { camera = true }
            try? await Task.sleep(for: .milliseconds(450))
            withAnimation(.easeOut(duration: 0.35)) { cameraContent = true }
            withAnimation(.spring(duration: 0.45, bounce: 0.25).delay(0.15)) { frameOpen = true }
        }
    }
    private func move(to state: OnboardingPresentation.InviteState) {
        switch state {
        case .scanning:
            withAnimation(.easeOut(duration: 0.3)) { checking = false; cameraLeaving = false; locked = false }
        case .checking, .accepted, .failed:
            guard !checking else { return }
            // 読めたら枠が縮み、カメラが左へ抜けて問い合わせへ（動画 29.7〜30.8 秒）。
            withAnimation(.spring(duration: 0.3, bounce: 0.3)) { locked = true }
            Task {
                try? await Task.sleep(for: .milliseconds(450))
                withAnimation(.easeIn(duration: 0.3)) { cameraLeaving = true }
                try? await Task.sleep(for: .milliseconds(250))
                withAnimation(.easeOut(duration: 0.4)) { checking = true }
            }
        }
    }
}
// 押したボタンの場所から画面いっぱいへ広がる。
private struct ExpandFrom: ViewModifier {
    let size: CGSize
    var done = false
    func body(content: Content) -> some View {
        content.scaleEffect(x: done ? 1 : 336 / size.width, y: done ? 1 : 56 / size.height, anchor: .topLeading)
            .offset(x: done ? 0 : 33.1, y: done ? 0 : SetupStyle.bottom(784, size))
    }
}
// カメラの四隅の枠。
struct ScanCorners: Shape {
    func path(in rect: CGRect) -> Path {
        let arm = rect.width * 0.2, radius = rect.width * 0.08
        var path = Path()
        let corners: [(CGPoint, CGFloat, CGFloat)] = [(CGPoint(x: rect.minX, y: rect.minY), 1, 1), (CGPoint(x: rect.maxX, y: rect.minY), -1, 1),
                                                      (CGPoint(x: rect.minX, y: rect.maxY), 1, -1), (CGPoint(x: rect.maxX, y: rect.maxY), -1, -1)]
        for (corner, sx, sy) in corners {
            path.move(to: CGPoint(x: corner.x, y: corner.y + sy * arm))
            path.addLine(to: CGPoint(x: corner.x, y: corner.y + sy * radius))
            path.addQuadCurve(to: CGPoint(x: corner.x + sx * radius, y: corner.y), control: corner)
            path.addLine(to: CGPoint(x: corner.x + sx * arm, y: corner.y))
        }
        return path.strokedPath(StrokeStyle(lineWidth: 6, lineCap: .round))
    }
}
// 問い合わせ中：雲と、光が流れる点の並び。文字は明るくなったり暗くなったりする。
private struct InviteChecking: View {
    @Bindable var model: OnboardingPresentation
    let size: CGSize
    var body: some View {
        ZStack(alignment: .topLeading) {
            Image("onboarding-cloud").resizable().frame(width: 180.4, height: 122.5)
                .offset(x: size.width / 2 - 90.2, y: 285.5).accessibilityHidden(true)
            CheckingDots(still: model.inviteState != .checking).offset(x: size.width / 2 - 27.4, y: 430.6)
            Group {
                switch model.inviteState {
                case .accepted:
                    CopyText(Copy("txt.invite.accepted")).font(OnboardingFont.intern(24)).foregroundStyle(AuthStage.green)
                        .accessibilityIdentifier("invite_checking.st.accepted")
                case .failed:
                    VStack(spacing: 26) {
                        CopyText(Copy("txt.invite.failed")).font(OnboardingFont.intern(17)).foregroundStyle(.black.opacity(0.46))
                            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("invite_checking.st.failed")
                        ArrowButton(copy: Copy("txt.invite.rescan"), action: model.rescan).accessibilityIdentifier("invite_checking.act.rescan")
                    }
                default:
                    TimelineView(.animation) { context in
                        let wave = (sin(context.date.timeIntervalSinceReferenceDate * 2 * .pi / 1.4) + 1) / 2
                        CopyText(Copy("txt.invite.checking")).font(OnboardingFont.intern(24)).foregroundStyle(.black.opacity(0.14 + 0.4 * wave))
                    }.accessibilityIdentifier("invite_checking.message")
                }
            }.padding(.horizontal, 33).frame(width: size.width).offset(y: 543)
        }
    }
}
private struct CheckingDots: View {
    let still: Bool
    var body: some View {
        TimelineView(.animation(paused: still)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            VStack(spacing: 9.4) {
                ForEach(0..<3, id: \.self) { row in
                    HStack(spacing: 9.4) {
                        ForEach(0..<3, id: \.self) { column in
                            let phase = time / 1.2 - Double(row + column) / 6
                            let light = still ? 1 : 0.45 + 0.55 * max(0, sin(phase * 2 * .pi))
                            RoundedRectangle(cornerRadius: 2.6).fill(Color(red: 67 / 255, green: 157 / 255, blue: 1).opacity(light))
                                .frame(width: 12.6, height: 12.6)
                        }
                    }
                }
            }
        }.accessibilityHidden(true)
    }
}

// MARK: 名前・プロフィール写真・街のアイコン（左上の「@」と右の雲は画面をまたいで残る）

struct SetupStage: View {
    @Bindable var model: OnboardingPresentation
    enum Step: Equatable {
        case name, avatar, icon
        init(_ destination: AccountRouter.Destination) {
            self = destination == .setup_avatar ? .avatar : destination == .setup_icon ? .icon : .name
        }
    }
    let step: Step
    @State private var shown: Step?
    @State private var atmark = false
    @State private var cloud = false
    @State private var content = false
    @State private var picking = false
    @FocusState private var nameFocused: Bool

    // 背の低い画面では、動画の寸法の画面を縮めて収める（VideoCanvas）。
    var body: some View { canvas.videoCanvas() }
    @ViewBuilder private var canvas: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack(alignment: .topLeading) {
                Color.white
                Image("onboarding-cloud").resizable().frame(width: 367, height: 249.1).blur(radius: 3)
                    .opacity(cloud ? 0.6 : 0).offset(x: cloud ? 150 : 230, y: 372).accessibilityHidden(true)
                Image(systemName: "at").resizable().fontWeight(.semibold).scaledToFit()
                    .foregroundStyle(LinearGradient(colors: [Color(red: 0, green: 165 / 255, blue: 1), Color(red: 166 / 255, green: 223 / 255, blue: 1)],
                                                    startPoint: .top, endPoint: .bottom))
                    .frame(width: 79.4, height: 81.1).offset(x: 37.1, y: 136.5)
                    .opacity(atmark ? 1 : 0).blur(radius: atmark ? 0 : 8).accessibilityHidden(true)
                if let shown, shown != .name {
                    badge(shown).offset(x: 86.5, y: 176.5).opacity(content ? 1 : 0).scaleEffect(content ? 1 : 0.6, anchor: .center)
                }
                if let shown { parts(shown, size) }
            }.frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .ignoresSafeArea().ignoresSafeArea(.keyboard).preferredColorScheme(.light).statusBarHidden()
        .foregroundStyle(.black)
        .disabled(model.busy)
        .onAppear { enter() }
        .onChange(of: step) { _, next in change(to: next) }
        .modifier(OptionalIdentifier(identifier: shown == .name ? "setup_name" : nil))
        .modifier(OptionalIdentifier(identifier: shown == .avatar ? "setup_avatar" : nil))
        .modifier(OptionalIdentifier(identifier: shown == .icon ? "setup_icon" : nil))
        .sheet(isPresented: $picking) {
            SquarePhotoPicker { result in
                picking = false
                guard let result else { return }
                do { model.photo = try result.get(); model.error = nil }
                catch { model.error = Copy("txt.profile.upload_failed") }
            }.ignoresSafeArea()
        }
    }

    // 「@」の右下の丸：写真を選ぶ前は灰色の人の印。
    private func badge(_ step: Step) -> some View {
        Button { picking = true } label: {
            ZStack {
                Circle().fill(.white)
                Group {
                    // 選ぶ前は superassets/icon.png（写真もアイコンも同じ）。選んだらその画像。
                    if let data = model.photo, let image = UIImage(data: data) { Image(uiImage: image).resizable().scaledToFill() }
                    else { Image("setup-badge").resizable().scaledToFill().frame(width: 57, height: 57) }
                }.frame(width: 51, height: 51).clipShape(.circle)
            }.frame(width: 57, height: 57).shadow(color: .black.opacity(0.08), radius: 3, y: 1)
        }.buttonStyle(.plain)
            .modifier(OptionalIdentifier(identifier: step == .avatar ? "setup_avatar.preview" : "setup_icon.preview"))
            .accessibilityLabel(Copy("txt.profile.pick_photo").text)
    }

    @ViewBuilder private func parts(_ step: Step, _ size: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            CopyText(Copy(step == .name ? "txt.setup.name_title" : step == .avatar ? "txt.setup.avatar_title" : "txt.setup.icon_title"))
                .font(OnboardingFont.dot(29)).fixedSize().offset(x: 36.1, y: 282.6)
                .modifier(OptionalIdentifier(identifier: step == .name ? "setup_name.title" : nil))
                .modifier(OptionalIdentifier(identifier: step == .avatar ? "setup_avatar.title" : nil))
                .modifier(OptionalIdentifier(identifier: step == .icon ? "setup_icon.title" : nil))
            Group {
                if step == .avatar { SetupNote(copy: Copy("txt.profile.avatar_note")).accessibilityIdentifier("setup_avatar.note") }
                if step == .icon { SetupNote(copy: Copy("txt.icon.pool_note")).accessibilityIdentifier("setup_icon.note") }
            }.frame(width: 330, alignment: .leading).offset(x: 38.3, y: 331)
            if step == .name { nameField.padding(.horizontal, 33.1).frame(width: size.width).offset(y: 394.6) }
            action(step).padding(.horizontal, 33.1).frame(width: size.width).offset(y: 470)
            status(step).padding(.horizontal, 40).frame(width: size.width, alignment: .leading).offset(y: 538)
            links(step).frame(width: size.width).offset(y: SetupStyle.bottom(812, size))
        }
        .opacity(content ? 1 : 0).blur(radius: content ? 0 : 6).offset(y: content ? 0 : 10)
    }

    private var nameField: some View {
        HStack(spacing: 6) {
            Text(verbatim: "@").font(OnboardingFont.intern(22, .semibold)).foregroundStyle(.black.opacity(0.6))
            TextField("", text: $model.name, prompt: Text(verbatim: Copy("txt.profile.name_placeholder").text)
                .font(OnboardingFont.intern(20)).foregroundColor(.black.opacity(0.13)))
                .font(OnboardingFont.intern(20, .semibold)).foregroundStyle(.black.opacity(0.8))
                .textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.next)
                .focused($nameFocused).onSubmit { Task { await model.saveName() } }
                .accessibilityLabel(Copy("txt.profile.name_placeholder").text).accessibilityIdentifier("setup_name.act.name")
        }.padding(.horizontal, 14).frame(height: 55.4)
            // 右の雲が透けてぼける（動画）。
            .background(SetupStyle.field.opacity(0.7), in: .capsule).background(.ultraThinMaterial, in: .capsule)
    }

    @ViewBuilder private func action(_ step: Step) -> some View {
        switch step {
        case .name:
            ArrowButton(copy: Copy("txt.common.next"), busy: model.busy) { nameFocused = false; Task { await model.saveName() } }
                .accessibilityIdentifier("setup_name.act.next")
        case .avatar:
            if model.photo == nil {
                ArrowButton(copy: Copy("txt.profile.pick_photo")) { picking = true }.accessibilityIdentifier("setup_avatar.act.pick")
            } else {
                ArrowButton(copy: Copy("txt.common.next"), busy: model.busy) { Task { await model.savePhoto(avatar: true) } }
                    .accessibilityIdentifier("setup_avatar.act.next")
            }
        case .icon:
            if model.photo == nil {
                ArrowButton(copy: Copy("txt.profile.pick_photo")) { picking = true }.accessibilityIdentifier("setup_icon.act.pick")
            } else {
                ArrowButton(copy: Copy("txt.common.next"), busy: model.busy) { Task { await model.savePhoto(avatar: false) } }
                    .accessibilityIdentifier("setup_icon.act.next")
            }
        }
    }

    @ViewBuilder private func status(_ step: Step) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if step != .name && model.photo != nil {
                Button { picking = true } label: { CopyText(Copy("txt.profile.change_photo")) }.buttonStyle(.plain)
                    .font(OnboardingFont.intern(15)).foregroundStyle(.black.opacity(0.46))
                    .accessibilityLabel(Copy("txt.profile.change_photo").text)
                    .modifier(OptionalIdentifier(identifier: step == .avatar ? "setup_avatar.act.crop" : nil))
            }
            if model.busy && step == .avatar { SetupStatus(copy: Copy("txt.common.saving")).accessibilityIdentifier("setup_avatar.st.uploading") }
            if model.busy && step == .icon { SetupStatus(copy: Copy("txt.common.saving")).accessibilityIdentifier("setup_icon.st.uploading") }
            if let error = model.error, !model.busy {
                switch step {
                case .name:
                    SetupStatus(copy: error)
                        .modifier(OptionalIdentifier(identifier: model.errorWord == "name_taken" ? "setup_name.st.taken" : nil))
                        .modifier(OptionalIdentifier(identifier: model.errorWord == "invalid_input" ? "setup_name.st.invalid" : nil))
                case .avatar: SetupStatus(copy: error).accessibilityIdentifier("setup_avatar.st.failed")
                case .icon: SetupStatus(copy: error).accessibilityIdentifier("setup_icon.st.failed")
                }
            }
        }
    }

    @ViewBuilder private func links(_ step: Step) -> some View {
        HStack(spacing: 22) {
            switch step {
            case .name:
                SetupLink(copy: Copy("txt.common.other_account")) { model.confirmingLogout = true }.accessibilityIdentifier("setup_name.act.logout")
                SetupLink(copy: Copy("txt.account.delete")) { model.beginWithdrawal() }.accessibilityIdentifier("setup_name.act.withdraw")
            case .avatar:
                SetupLink(copy: Copy("txt.common.other_account")) { model.confirmingLogout = true }.accessibilityIdentifier("setup_avatar.act.logout")
                SetupLink(copy: Copy("txt.account.delete")) { model.beginWithdrawal() }.accessibilityIdentifier("setup_avatar.act.withdraw")
            case .icon:
                SetupLink(copy: Copy("txt.common.other_account")) { model.confirmingLogout = true }.accessibilityIdentifier("setup_icon.act.logout")
                SetupLink(copy: Copy("txt.account.delete")) { model.beginWithdrawal() }.accessibilityIdentifier("setup_icon.act.withdraw")
            }
        }
    }

    // 問い合わせのあと：「@」がぼかしから現れ、雲が右から入り、中身が続く（動画 33.0〜34.4 秒）。
    private func enter() {
        shown = step
        withAnimation(.easeOut(duration: 0.35)) { atmark = true }
        withAnimation(.easeOut(duration: 0.6).delay(0.25)) { cloud = true }
        withAnimation(.easeOut(duration: 0.35).delay(0.3)) { content = true }
    }
    // 段が進むとき：中身がぼけて消え、入れ替わって現れる。「@」と雲は残る（動画 36.6〜38.0 秒）。
    private func change(to next: Step) {
        nameFocused = false
        withAnimation(.easeIn(duration: 0.25)) { content = false }
        Task {
            try? await Task.sleep(for: .milliseconds(380))
            shown = next
            withAnimation(.easeOut(duration: 0.35)) { content = true }
        }
    }
}

// MARK: 完了（ドアから自分の写真が出て、真ん中で大きくなる）

struct WelcomeDoneScreen: View {
    @Bindable var model: OnboardingPresentation
    @State private var reveal: CGFloat = 0
    @State private var entering: CGFloat = AuthStage.enteringOut
    @State private var avatarShown = false
    @State private var avatarOut = false
    @State private var grown = false
    @State private var named = false
    @State private var gauge = false
    @State private var start = Date()
    // 写真は一度だけ読む（描き直すたびに読むと、文が出るときに写真がちらつく）。
    @State private var photo: UIImage?

    private static let doorFull = ExitSign.door.width / ExitSign.reach

    // 背の低い画面では、動画の寸法の画面を縮めて収める（VideoCanvas）。
    var body: some View { canvas.videoCanvas() }
    @ViewBuilder private var canvas: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack(alignment: .topLeading) {
                Color.white
                ExitSign(unit: AuthStage.unit, reveal: reveal, person: 0, entering: entering)
                    .offset(x: AuthStage.door.x, y: AuthStage.door.y)
                avatar(size).opacity(avatarShown ? 1 : 0)
                VStack(alignment: .leading, spacing: 2) {
                    LoadContent(state: model.profile, retry: { Task { await model.loadProfile() } }) { name in
                        CopyText(Copy("txt.setup.done_name", name)).accessibilityIdentifier("welcome_done.name")
                    }
                    CopyText(Copy("txt.setup.done_message")).accessibilityIdentifier("welcome_done.message")
                }.font(OnboardingFont.intern(30)).foregroundStyle(.black)
                    .offset(x: 49.2, y: 494.4).opacity(named ? 1 : 0)
                countdown(size).opacity(gauge ? 1 : 0)
                Button(action: model.router.finishWelcome) {
                    HStack(spacing: 4) {
                        CopyText(Copy("txt.setup.go_home"))
                        Image(systemName: "arrow.right").font(.system(size: 12, weight: .medium)).accessibilityHidden(true)
                    }.font(OnboardingFont.intern(15)).foregroundStyle(.black.opacity(0.46))
                }.buttonStyle(.plain).accessibilityLabel(Copy("txt.setup.go_home").text).accessibilityIdentifier("welcome_done.act.go_home")
                    .frame(width: size.width).offset(y: SetupStyle.bottom(800, size)).opacity(gauge ? 1 : 0)
            }.frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .ignoresSafeArea().preferredColorScheme(.light).statusBarHidden()
        .onAppear { photo = model.avatar.flatMap(UIImage.init(data:)); play() }
        .accessibilityIdentifier("welcome_done")
    }

    // 小さいとき：直径 102、中心 (191.8, 280.7)。ドアから出る前はドアの中ほど。大きいとき：直径 241.5、中心 (192.2, 326.9)。
    private func avatar(_ size: CGSize) -> some View {
        // 大きいときの寸法で描き、拡大・縮小で動かす（写真の寸法を動かすと、写真だけ小さいまま残る）。
        let full: CGFloat = 241.5
        let side: CGFloat = grown ? full : 102
        // 出たあとは画面の真ん中（402 の画面で 192 前後。広い画面でも真ん中に）。
        let middle = size.width / 2 - 201
        let center = grown ? CGPoint(x: 192.2 + middle, y: 326.9) : avatarOut ? CGPoint(x: 191.8 + middle, y: 280.7) : CGPoint(x: 84.5, y: 272.4)
        return ZStack {
            Circle().fill(SetupStyle.ring)
            Group {
                if let photo { Image(uiImage: photo).resizable().scaledToFill() }
                else {
                    ZStack {
                        Color(white: 229 / 255)
                        Image(systemName: "person.fill").resizable().scaledToFit().foregroundStyle(Color(white: 110 / 255))
                            .frame(width: full * 0.5).offset(y: full * 0.1)
                    }
                }
            }.frame(width: full * 0.9, height: full * 0.9).clipShape(.circle)
        }.frame(width: full, height: full).scaleEffect(side / full).position(center).accessibilityHidden(true)
    }

    private func countdown(_ size: CGSize) -> some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { context in
            let elapsed = context.date.timeIntervalSince(start)
            let left = max(0, 1 - elapsed / DeviceRules.welcomeDuration)
            VStack(alignment: .leading, spacing: 5.7) {
                // コードの再送と同じゲージ（招待の QR の TickGauge の緑）。
                TickGauge(fraction: left, ink: AuthStage.green, width: 327.7)
                CopyText(Copy("txt.setup.done_countdown", String(Int(DeviceRules.welcomeDuration))))
                    .font(OnboardingFont.intern(15)).foregroundStyle(.black.opacity(0.29)).padding(.leading, 1.7)
                    .accessibilityIdentifier("welcome_done.countdown")
            }
        }.offset(x: 32, y: SetupStyle.bottom(682.9, size))
    }

    // 動画 47.8〜53.0 秒：ドアが現れ、人が入り、写真がドアから右へ出る。ドアが消え、写真が真ん中で大きくなり、文が出る。
    private func play() {
        start = .now
        withAnimation(.linear(duration: 0.25)) { reveal = Self.doorFull }
        withAnimation(.easeOut(duration: 0.25).delay(0.5)) { entering = 0 }
        withAnimation(.easeOut(duration: 0.15).delay(1.0)) { avatarShown = true }
        withAnimation(.easeOut(duration: 0.45).delay(1.05)) { avatarOut = true }
        withAnimation(.easeOut(duration: 0.3).delay(1.0)) { gauge = true }
        withAnimation(.easeIn(duration: 0.4).delay(2.5)) { reveal = 0 }
        withAnimation(.spring(duration: 0.45, bounce: 0.2).delay(4.0)) { grown = true }
        withAnimation(.easeOut(duration: 0.3).delay(5.0)) { named = true }
    }
}

// MARK: 退会の確かめ（動画にない。動画と同じ形）

struct WithdrawScreen: View {
    @Bindable var model: OnboardingPresentation
    let cancel: () -> Void
    // 背の低い画面では、動画の寸法の画面を縮めて収める（VideoCanvas）。
    var body: some View { canvas.videoCanvas() }
    @ViewBuilder private var canvas: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack(alignment: .topLeading) {
                Color.white
                VStack(alignment: .leading, spacing: 18) {
                    CopyText(Copy("txt.withdraw.title")).font(OnboardingFont.dot(29)).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("withdraw.title")
                    SetupNote(copy: Copy("txt.withdraw.detail")).accessibilityIdentifier("withdraw.detail")
                }.padding(.horizontal, 36.1).frame(width: size.width, alignment: .leading).offset(y: 140.4)
                VStack(alignment: .leading, spacing: 14) {
                    if model.busy { SetupStatus(copy: Copy("txt.withdraw.working")).accessibilityIdentifier("withdraw.st.working") }
                    if let error = model.error { SetupStatus(copy: error) }
                    ArrowButton(copy: Copy("txt.withdraw.confirm"), color: Color(red: 1, green: 59 / 255, blue: 48 / 255), busy: model.busy) {
                        model.confirmingWithdraw = true
                    }.accessibilityIdentifier("withdraw.act.confirm")
                    SetupLink(copy: Copy("txt.common.cancel"), action: cancel).frame(maxWidth: .infinity).padding(.top, 8)
                        .accessibilityIdentifier("withdraw.act.cancel")
                }.padding(.horizontal, 33.1).frame(width: size.width, height: SetupStyle.bottom(780, size), alignment: .bottomLeading)
                    .disabled(model.busy)
            }.frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .ignoresSafeArea().preferredColorScheme(.light).statusBarHidden().foregroundStyle(.black)
        .accessibilityIdentifier("withdraw")
        .overlay {
            if model.confirmingWithdraw {
                ConfirmDialog(title: Copy("txt.withdraw.title"), detail: Copy("txt.withdraw.detail"),
                    yes: Copy("txt.withdraw.confirm"), destructive: true,
                    onConfirm: { Task { await model.confirmWithdrawal() } }, onCancel: model.cancelWithdrawal)
            }
        }
    }
}

// 仮：Figma §6-3 の街のアイコン。正式な素材への差し替え口はここだけ。
enum DefaultStreetIcon { static let asset = "onboarding-default-icon" }
