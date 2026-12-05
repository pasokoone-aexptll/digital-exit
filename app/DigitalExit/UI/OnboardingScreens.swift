import SwiftUI

extension View {
    func onboardingSlot(_ y: CGFloat, inset: CGFloat = 25) -> some View {
        frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, inset).padding(.top, y)
    }
}
struct OnboardingText: View {
    let copy: Copy
    var body: some View {
        CopyText(copy).font(ComponentStyle.rounded(14, .semibold)).foregroundStyle(Color(white: 158 / 255))
            .fixedSize(horizontal: false, vertical: true)
    }
}
struct OnboardingLink: View {
    let copy: Copy
    let action: () -> Void
    var body: some View {
        Button(action: action) { CopyText(copy).frame(maxWidth: .infinity) }
            .font(ComponentStyle.rounded(14, .semibold)).foregroundStyle(Color(white: 158 / 255))
            .accessibilityLabel(copy.text)
    }
}
struct OnboardingScreens: View {
    @Bindable var model: OnboardingPresentation
    var body: some View {
        Group {
            switch model.router.destination {
            case .consent: ConsentScreen(model: model)
            case .invite_scan:
                if model.inviteState == .scanning { InviteScanScreen(model: model) }
                else { InviteCheckingScreen(model: model) }
            case .setup_name: SetupNameScreen(model: model)
            case .setup_avatar: SetupPhotoScreen(model: model, avatar: true)
            case .setup_icon: SetupPhotoScreen(model: model, avatar: false)
            case .welcome_done: WelcomeDoneScreen(model: model)
            default: EmptyView()
            }
        }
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
struct ConsentScreen: View {
    @Bindable var model: OnboardingPresentation
    @Environment(\.openURL) private var openURL
    var body: some View {
        AuthCanvas {
            VStack(spacing: 10) {
                CopyText(Copy("txt.consent.title")).font(ComponentStyle.rounded(18, .semibold)).accessibilityIdentifier("consent.title")
                CopyText(Copy("txt.consent.age_private")).font(ComponentStyle.rounded(14, .regular)).foregroundStyle(.black.opacity(0.22))
                    .accessibilityIdentifier("consent.age_private")
            }.frame(maxWidth: .infinity).padding(.top, 72)
            VStack(spacing: 0) {
                ageRow("under13", Copy("txt.consent.age_under13")).accessibilityIdentifier("consent.age.act.under13")
                Divider().padding(.horizontal, 14)
                ageRow("13_17", Copy("txt.consent.age_13_17")).accessibilityIdentifier("consent.age.act.13_17")
                Divider().padding(.horizontal, 14)
                ageRow("18_plus", Copy("txt.consent.age_18_plus")).accessibilityIdentifier("consent.age.act.18_plus")
            }.background(.white, in: .rect(cornerRadius: 25)).frame(maxWidth: .infinity).padding(.leading, 26).padding(.trailing, 15).padding(.top, 135)
            VStack(alignment: .leading, spacing: 16) {
                CopyText(Copy("txt.consent.meetup_notice")).accessibilityIdentifier("consent.meetup_notice")
                if model.age == "under13" {
                    CopyText(Copy("txt.consent.under13_blocked")).font(ComponentStyle.rounded(15, .semibold)).foregroundStyle(.red)
                        .padding(.horizontal, 18).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(.white, in: .rect(cornerRadius: 25)).accessibilityIdentifier("consent.age.st.under13")
                }
            }.font(ComponentStyle.rounded(14, .regular)).foregroundStyle(.black.opacity(0.22)).onboardingSlot(292)
            VStack(spacing: 14) {
                LoadContent(state: model.policy, retry: { Task { await model.loadPolicy() } }) { policy in
                    VStack(spacing: 0) {
                        policyLink(Copy("txt.consent.read_terms"), url: policy["terms_url"].string).accessibilityIdentifier("consent.act.terms")
                        Divider().padding(.horizontal, 14)
                        policyLink(Copy("txt.consent.read_privacy"), url: policy["privacy_url"].string).accessibilityIdentifier("consent.act.privacy")
                    }.background(.white, in: .rect(cornerRadius: 25))
                }
                VStack(spacing: 0) {
                    consentCheck(Copy("txt.consent.agree_label"), selected: model.agreed, action: model.toggleAgreement)
                        .accessibilityLabel(Copy("txt.consent.agree_label").text).accessibilityIdentifier("consent.act.agree_switch")
                    if model.age == "13_17" {
                        Divider().padding(.horizontal, 18)
                        consentCheck(Copy("txt.consent.guardian"), selected: model.guardian, action: model.toggleGuardian)
                            .accessibilityLabel(Copy("txt.consent.guardian").text).accessibilityIdentifier("consent.guardian.act.check")
                    }
                }.background(.white, in: .rect(cornerRadius: 25))

                if let error = model.error { OnboardingText(copy: error) }
                HStack {
                    Button { Task { await model.decline() } } label: {
                        CopyText(Copy(model.member ? "txt.consent.decline_member" : "txt.consent.decline_unregistered"))
                    }.font(.callout).foregroundStyle(.black).accessibilityIdentifier("consent.act.decline")
                    Spacer()
                    if model.member {
                        Button { model.confirmingLogout = true } label: { CopyText(Copy("txt.common.logout")) }
                            .accessibilityLabel(Copy("txt.common.logout").text).accessibilityIdentifier("consent.act.logout")
                    }
                }.padding(.horizontal, 14).padding(.top, 22)
                Button { Task { await model.acceptConsent() } } label: {
                    HStack(spacing: 8) {
                        if model.busy { ProgressView().controlSize(.small).tint(.white) }
                        CopyText(Copy(model.busy ? "txt.common.saving" : "txt.consent.next"))
                    }.font(ComponentStyle.rounded(17, .semibold)).foregroundStyle(.white).frame(maxWidth: .infinity)
                }.buttonStyle(.glassProminent).tint(.blue).controlSize(.large)
                    .disabled(!model.canConsent).accessibilityIdentifier("consent.act.next")
            }.onboardingSlot(426).disabled(model.busy)
        }.disabled(model.busy)
            .overlay {
                if model.busy {
                    Color.black.opacity(0.3).ignoresSafeArea().contentShape(Rectangle())
                        .accessibilityIdentifier("consent.st.saving")
                }
            }.accessibilityIdentifier("consent")
    }
    private func consentCheck(_ copy: Copy, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 10) {
                CopyText(copy).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image("onboarding-check").resizable().frame(width: 17.651, height: 13.5)
                    .opacity(selected ? 1 : 0).accessibilityHidden(true)
            }.font(ComponentStyle.rounded(14)).padding(.horizontal, 18).padding(.vertical, 12)
                .contentShape(Rectangle())
        }.buttonStyle(.plain).foregroundStyle(.black).accessibilityLabel(copy.text)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
    func ageRow(_ value: String, _ copy: Copy) -> some View {
        Button { model.selectAge(value) } label: {
            HStack {
                CopyText(copy); Spacer()
                if model.age == value { Image("onboarding-check").resizable().frame(width: 17.651, height: 13.5) }
            }.padding(.horizontal, 18).frame(height: 44).contentShape(Rectangle())
        }.font(ComponentStyle.rounded(17, .semibold)).foregroundStyle(.black).accessibilityLabel(copy.text).disabled(model.busy)
    }
    func policyLink(_ copy: Copy, url: String?) -> some View {
        Button { if let url = url.flatMap(URL.init(string:)) { openURL(url) } } label: {
            HStack { CopyText(copy); Spacer(); Image("onboarding-chevron").frame(width: 18, height: 24) }
                .padding(.horizontal, 18).frame(height: 48)
        }.font(ComponentStyle.rounded(17, .regular)).foregroundStyle(.black.opacity(0.47)).accessibilityLabel(copy.text)
    }
}
struct InviteScanScreen: View {
    @Bindable var model: OnboardingPresentation
    var sample = false
    @Environment(\.scenePhase) private var phase
    var body: some View {
        AuthCanvas {
            CopyText(Copy("txt.invite.scan_title")).font(ComponentStyle.rounded(22, .semibold))
                .onboardingSlot(100).accessibilityIdentifier("invite_scan.title")
            ZStack(alignment: .bottom) {
                Color(white: 0.1)
                if !sample && !model.cameraDenied {
                    InviteCamera(scanned: { code in Task { await model.scan(code) } }, denied: { model.cameraDenied = true })
                }
                CopyText(Copy("txt.invite.scan_guide")).font(ComponentStyle.rounded(14, .semibold)).foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true).padding(16).frame(maxWidth: .infinity, minHeight: 65, alignment: .topLeading)
                    .background(Color(white: 0.1), in: .rect(cornerRadius: 20)).padding(.horizontal, 10).padding(.bottom, 20)
                    .accessibilityIdentifier("invite_scan.guide")
            }.frame(height: 390).clipShape(.rect(cornerRadius: 25)).onboardingSlot(175).accessibilityIdentifier("invite_scan.camera")
            VStack {
                if model.cameraDenied { OnboardingText(copy: Copy("txt.invite.camera_denied")).accessibilityIdentifier("invite_scan.st.camera_denied") }
                if model.notInvite { OnboardingText(copy: Copy("txt.invite.not_invite")).accessibilityIdentifier("invite_scan.st.not_invite") }
                if let error = model.error { OnboardingText(copy: error) }
            }.multilineTextAlignment(.center).onboardingSlot(610, inset: 35)
            OnboardingLink(copy: Copy("txt.common.other_account")) { model.confirmingLogout = true }
                .onboardingSlot(730).accessibilityIdentifier("invite_scan.act.logout")
        }.accessibilityIdentifier("invite_scan")
            .onChange(of: phase) { _, next in if next == .active && !sample { model.cameraDenied = false } }
    }
}
struct InviteCheckingScreen: View {
    @Bindable var model: OnboardingPresentation
    var body: some View {
        AuthCanvas {
            AuthLogo(width: 150).onboardingSlot(190)
            if model.inviteState == .accepted {
                Image("onboarding-accepted").resizable().frame(width: 55, height: 55).frame(maxWidth: .infinity).padding(.top, 290).accessibilityHidden(true)
                CopyText(Copy("txt.invite.accepted")).font(ComponentStyle.rounded(14, .semibold)).foregroundStyle(.green)
                    .frame(maxWidth: .infinity).onboardingSlot(365, inset: 35).accessibilityIdentifier("invite_checking.st.accepted")
            } else if model.inviteState == .failed {
                OnboardingText(copy: Copy("txt.invite.failed")).multilineTextAlignment(.center).onboardingSlot(365, inset: 35)
                    .accessibilityIdentifier("invite_checking.st.failed")
                AuthButton(copy: Copy("txt.invite.rescan"), action: model.rescan).onboardingSlot(675).accessibilityIdentifier("invite_checking.act.rescan")
            } else {
                ProgressView().controlSize(.large).frame(maxWidth: .infinity).padding(.top, 302)
                CopyText(Copy("txt.invite.checking")).font(ComponentStyle.rounded(14, .semibold))
                    .frame(maxWidth: .infinity).onboardingSlot(365, inset: 35).accessibilityIdentifier("invite_checking.message")
            }
        }.accessibilityIdentifier("invite_checking")
    }
}
struct SetupNameScreen: View {
    @Bindable var model: OnboardingPresentation
    var body: some View {
        AuthCanvas {
            AuthLogo(width: 112).onboardingSlot(95)
            HStack(spacing: 0) {
                Text(verbatim: "@").foregroundStyle(model.name.isEmpty ? Color(white: 168 / 255) : .black)
                TextField("", text: $model.name, prompt: Text(verbatim: Copy("txt.profile.name_placeholder").text).foregroundStyle(Color(white: 168 / 255)))
                    .accessibilityLabel(Copy("txt.profile.name_placeholder").text).accessibilityIdentifier("setup_name.act.name")
            }.font(ComponentStyle.rounded(17, .semibold)).padding(.horizontal, 18).frame(height: 53)
                .background(.white, in: .capsule).textInputAutocapitalization(.never).autocorrectionDisabled().onboardingSlot(245)
            if let error = model.error {
                OnboardingText(copy: error).multilineTextAlignment(.center).onboardingSlot(535, inset: 35)
                    .modifier(OptionalIdentifier(identifier: model.errorWord == "name_taken" ? "setup_name.st.taken" : nil))
                    .modifier(OptionalIdentifier(identifier: model.errorWord == "invalid_input" ? "setup_name.st.invalid" : nil))
            }
            AuthButton(copy: Copy("txt.common.next")) { Task { await model.saveName() } }
                .disabled(model.busy).onboardingSlot(620).accessibilityIdentifier("setup_name.act.next")
            VStack(spacing: 14) {
                OnboardingLink(copy: Copy("txt.common.other_account")) { model.confirmingLogout = true }.accessibilityIdentifier("setup_name.act.logout")
                OnboardingLink(copy: Copy("txt.account.delete")) { model.beginWithdrawal() }.accessibilityIdentifier("setup_name.act.withdraw")
            }.onboardingSlot(720).disabled(model.busy)
        }.accessibilityIdentifier("setup_name")
    }
}
// 仮：Figma §6-3 の街のアイコン。正式な素材への差し替え口はここだけ。
enum DefaultStreetIcon {
    static let symbol = "person.fill"
    static var uiImage: UIImage { UIImage(systemName: symbol)!.withTintColor(.systemGray, renderingMode: .alwaysOriginal) }
    static let color = Color.gray
    static var image: Image { Image(systemName: symbol) }
}
struct DefaultStreetIconView: View {
    var body: some View {
        DefaultStreetIcon.image.resizable().scaledToFit().foregroundStyle(DefaultStreetIcon.color)
    }
}

struct SetupPhotoScreen: View {
    @Bindable var model: OnboardingPresentation
    let avatar: Bool
    @State private var picking = false
    var body: some View {
        AuthCanvas {
            AuthLogo(width: 112).onboardingSlot(95)
            Group {
                if avatar {
                    Button { picking = true } label: { preview.accessibilityIdentifier("setup_avatar.preview") }
                        .accessibilityLabel(Copy("txt.profile.pick_photo").text).accessibilityIdentifier("setup_avatar.act.crop")
                } else { preview.accessibilityIdentifier("setup_icon.preview") }
            }.frame(maxWidth: .infinity).padding(.top, 200)
            VStack(spacing: 20) {
                if avatar {
                    OnboardingText(copy: Copy("txt.profile.avatar_note")).accessibilityIdentifier("setup_avatar.note")
                    AuthButton(copy: Copy("txt.profile.pick_photo"), tint: .green) { picking = true }.accessibilityIdentifier("setup_avatar.act.pick")
                    AuthButton(copy: Copy("txt.common.next")) { Task { await model.savePhoto(avatar: true) } }
                        .disabled(model.photo == nil).accessibilityIdentifier("setup_avatar.act.next")
                } else {
                    OnboardingText(copy: Copy("txt.icon.pool_note")).frame(height: 19, alignment: .top).accessibilityIdentifier("setup_icon.note")
                    AuthButton(copy: Copy("txt.profile.pick_photo"), tint: .green) { picking = true }.accessibilityIdentifier("setup_icon.act.pick")
                    AuthButton(copy: Copy("txt.common.next")) { Task { await model.savePhoto(avatar: false) } }
                        .disabled(model.photo == nil).accessibilityIdentifier("setup_icon.act.next")
                }
            }.onboardingSlot(420)
            VStack {
                if model.busy {
                    if avatar { OnboardingText(copy: Copy("txt.common.saving")).accessibilityIdentifier("setup_avatar.st.uploading") }
                    else { OnboardingText(copy: Copy("txt.common.saving")).accessibilityIdentifier("setup_icon.st.uploading") }
                } else if let error = model.error {
                    if avatar { OnboardingText(copy: error).accessibilityIdentifier("setup_avatar.st.failed") }
                    else { OnboardingText(copy: error).accessibilityIdentifier("setup_icon.st.failed") }
                }
            }.frame(maxWidth: .infinity).multilineTextAlignment(.center).onboardingSlot(610, inset: 35)
            VStack(spacing: 14) {
                if avatar {
                    OnboardingLink(copy: Copy("txt.common.other_account")) { model.confirmingLogout = true }.accessibilityIdentifier("setup_avatar.act.logout")
                    OnboardingLink(copy: Copy("txt.account.delete")) { model.beginWithdrawal() }.accessibilityIdentifier("setup_avatar.act.withdraw")
                } else {
                    OnboardingLink(copy: Copy("txt.common.other_account")) { model.confirmingLogout = true }.accessibilityIdentifier("setup_icon.act.logout")
                    OnboardingLink(copy: Copy("txt.account.delete")) { model.beginWithdrawal() }.accessibilityIdentifier("setup_icon.act.withdraw")
                }
            }.onboardingSlot(740)
        }.disabled(model.busy)
            .modifier(OptionalIdentifier(identifier: avatar ? "setup_avatar" : "setup_icon"))
            .sheet(isPresented: $picking) {
                SquarePhotoPicker { result in
                    picking = false
                    guard let result else { return }
                    do { model.photo = try result.get(); model.error = nil }
                    catch { model.error = Copy("txt.profile.upload_failed") }
                }.ignoresSafeArea()
            }
    }
    var preview: some View {
        Group {
            if let data = model.photo, let image = UIImage(data: data) { Image(uiImage: image).resizable().scaledToFill() }
            else if !avatar { DefaultStreetIconView() }
            else { Color.white }
        }.frame(width: 180, height: 180).clipShape(.rect(cornerRadius: avatar ? 21 : 27.125))
            .padding(avatar ? 0 : 9.042)
            .background(.white, in: .rect(cornerRadius: avatar ? 21 : 36.167))
            .shadow(color: .black.opacity(avatar ? 0 : 0.1), radius: 7.814, y: 5.167)
            .frame(width: 180, height: 180)
    }
}
struct WelcomeDoneScreen: View {
    @Bindable var model: OnboardingPresentation
    var body: some View {
        AuthCanvas {
            AuthLogo(width: 150).onboardingSlot(180)
            VStack(alignment: .leading, spacing: 12) {
                LoadContent(state: model.profile, retry: { Task { await model.loadProfile() } }) { name in
                    CopyText(Copy("txt.setup.done_name", name)).font(ComponentStyle.rounded(28, .semibold)).accessibilityIdentifier("welcome_done.name")
                }
                CopyText(Copy("txt.setup.done_message")).font(ComponentStyle.rounded(23, .semibold)).accessibilityIdentifier("welcome_done.message")
            }.onboardingSlot(270)
            Image("auth-cloud").resizable().frame(width: 362.712, height: 246.358).offset(x: 155, y: 370).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 16) {
                OnboardingText(copy: Copy("txt.setup.done_countdown", String(Int(DeviceRules.welcomeDuration)))).accessibilityIdentifier("welcome_done.countdown")
                AuthButton(copy: Copy("txt.setup.go_home"), tint: .green, action: model.router.finishWelcome).accessibilityIdentifier("welcome_done.act.go_home")
            }.onboardingSlot(650)
        }.accessibilityIdentifier("welcome_done")
    }
}
struct WithdrawScreen: View {
    @Bindable var model: OnboardingPresentation
    let cancel: () -> Void
    var body: some View {
        AuthCanvas {
            AuthLogo(width: 112).onboardingSlot(95)
            VStack(alignment: .leading, spacing: 24) {
                CopyText(Copy("txt.withdraw.title")).font(ComponentStyle.rounded(23, .semibold)).accessibilityIdentifier("withdraw.title")
                CopyText(Copy("txt.withdraw.detail")).font(ComponentStyle.rounded(16, .semibold)).foregroundStyle(Color(white: 158 / 255))
                    .accessibilityIdentifier("withdraw.detail")
            }.onboardingSlot(210)
            VStack {
                if model.busy { OnboardingText(copy: Copy("txt.withdraw.working")).accessibilityIdentifier("withdraw.st.working") }
                if let error = model.error { OnboardingText(copy: error) }
            }.frame(maxWidth: .infinity).onboardingSlot(530, inset: 35)
            VStack(spacing: 18) {
                AuthButton(copy: Copy("txt.withdraw.confirm"), tint: .red) { model.confirmingWithdraw = true }.accessibilityIdentifier("withdraw.act.confirm")
                OnboardingLink(copy: Copy("txt.common.cancel"), action: cancel).accessibilityIdentifier("withdraw.act.cancel")
            }.onboardingSlot(620).disabled(model.busy)
        }.accessibilityIdentifier("withdraw")
            .overlay {
                if model.confirmingWithdraw {
                    ConfirmDialog(title: Copy("txt.withdraw.title"), detail: Copy("txt.withdraw.detail"),
                        yes: Copy("txt.withdraw.confirm"), destructive: true,
                        onConfirm: { Task { await model.confirmWithdrawal() } }, onCancel: model.cancelWithdrawal)
                }
            }
    }
}
