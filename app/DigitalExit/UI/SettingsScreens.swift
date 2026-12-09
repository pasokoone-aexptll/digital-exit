import SwiftUI

struct SettingsScreens: View {
    @Bindable var model: SettingsPresentation
    var isOperator = false
    var openOperator: () -> Void = {}
    var openSafety: (String) -> Void = { _ in }
    let back: () -> Void
    var bottomBar: AnyView
    @State private var picking = false
    @State private var scrollOffset: CGFloat = 0
    @State private var nameWidth: CGFloat = 0
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    private let pink = Color(red: 1, green: 206/255, blue: 221/255)
    private let purple = Color(red: 203/255, green: 48/255, blue: 224/255)
    private let green = Color(red: 38/255, green: 195/255, blue: 76/255)
    // 下のページ（プロフィール・街のアイコン・招待・ブロック・アカウント）は、標準の NavigationStack の push で開く（右から入り、左の端から戻れる）。
    // 見た目（独自の戻るボタン・背景）は今のまま。
    var safetyPage: Binding<String?> = .constant(nil)
    var safetyContent: (String) -> AnyView = { _ in AnyView(EmptyView()) }
    // Home のチケットから拡大して開くとき（fullScreenCover）は、下のページだけを描く（設定の最初の画面を通さない）。
    var standalone = false
    // 戻る動きの間も、閉じたページを描き続ける。
    @State private var lastScreen: SettingsPresentation.Screen = .settings
    @State private var lastSafety = ""
    private var shown: SettingsPresentation.Screen { model.screen == .settings ? lastScreen : model.screen }
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                VStack(spacing: 0) {
                    if standalone { page } else {
                    NavigationStack {
                        settings
                            .navigationDestination(isPresented: Binding(get: { model.screen != .settings }, set: { if !$0, model.screen != .settings { back() } })) {
                                page
                            }
                            .navigationDestination(isPresented: Binding(get: { safetyPage.wrappedValue != nil }, set: { if !$0 { safetyPage.wrappedValue = nil } })) {
                                safetyContent(safetyPage.wrappedValue ?? lastSafety).ignoresSafeArea().toolbar(.hidden, for: .navigationBar)
                            }
                    }
                    }
                    bottomBar
                }
                if (model.confirmingLogout && safetyPage.wrappedValue != "account") || model.revokeID != nil {
                    ConfirmDialog(title: Copy(model.confirmingLogout ? "txt.settings.logout_confirm" : "txt.invite.revoke_confirm"),
                        detail: nil, yes: Copy(model.confirmingLogout ? "txt.common.logout" : "txt.invite.revoke"), no: Copy("txt.common.cancel"), destructive: true,
                        onConfirm: { Task { if model.confirmingLogout { await model.confirmLogout() } else { await model.confirmRevoke() } } },
                        onCancel: { model.cancelLogout(); model.cancelRevoke() }).frame(maxHeight: .infinity)
                }
            }.frame(width: geo.size.width, height: geo.size.height)
                // 招待のページはタブのバーを出さないので、その場所も同じ背景にする。
                .background(Color(white: 246/255))
        }.ignoresSafeArea().preferredColorScheme(.light)
            .sheet(isPresented: $picking) { SquarePhotoPicker { value in picking = false; Task { await model.selectedPhoto(value) } }.ignoresSafeArea() }
            .task(id: model.screen) { await model.refresh() }
            .onChange(of: model.screen) { _, value in if value != .settings { lastScreen = value } }
            .onChange(of: safetyPage.wrappedValue) { _, value in if let value { lastSafety = value } }
            .onChange(of: phase) { _, value in if value == .active { Task { await model.refresh() } } }
    }
    // 下のページ（テストでは NavigationStack を通さずに描く）。
    var page: some View {
        ZStack(alignment: .top) {
            Color(white: 246/255)
            if shown == .profile_edit { pink.frame(height: 195) }
            if shown == .street_icon {
                LinearGradient(colors: [Color(red: 2/255, green: 136/255, blue: 1), Color(red: 151/255, green: 203/255, blue: 250/255), Color(white: 246/255)], startPoint: .top, endPoint: .bottom).frame(height: 336)
            }
            Group {
                switch shown {
                case .settings: Color.clear
                case .profile_edit: profile
                case .street_icon: street
                case .invite: invite
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            if shown != .settings {
                HStack {
                    Button(action: back) { Image(systemName: "chevron.left").font(.system(size: 22)).frame(width: 48, height: 48) }
                        .buttonStyle(.plain).glassSurface(.regular.asButton(), in: .circle).foregroundStyle(.black)
                        .accessibilityLabel(Copy("txt.common.back").text)
                        .modifier(OptionalIdentifier(identifier: shown == .profile_edit ? "profile_edit.act.back" : nil))
                        .modifier(OptionalIdentifier(identifier: shown == .street_icon ? "street_icon.act.back" : nil))
                        .modifier(OptionalIdentifier(identifier: shown == .invite ? "invite.act.back" : nil))
                    Spacer()
                    if shown == .profile_edit {
                        Button { Task { await model.saveProfile() } } label: { Image(systemName: "checkmark").font(.system(size: 24)).frame(width: 49, height: 49) }
                            .buttonStyle(.plain).foregroundStyle(.white).glassSurface(.regular.tint(purple).asButton(), in: .circle).disabled(model.busy || model.profile.value == nil)
                            .accessibilityLabel(Copy("txt.common.save").text).accessibilityIdentifier("profile_edit.act.save")
                    }
                }.padding(.horizontal, 23).padding(.top, ComponentStyle.screenTop)
            }
            pageToast.padding(.top, ComponentStyle.screenTop + 56).padding(.horizontal, 16)
                .animation(.easeInOut(duration: 0.2), value: model.message)
        }.ignoresSafeArea().toolbar(.hidden, for: .navigationBar)
    }
    private func picture(_ path: StorageImage?, side: CGFloat, fallback: Bool = false, radius: CGFloat? = nil) -> some View {
        Group {
            if let path, let image = model.images[path] { Image(uiImage: image).resizable().scaledToFill() }
            else if fallback { DefaultStreetIcon.image.resizable().scaledToFill() }
            else { Color(white: 0.88) }
        }.frame(width: side, height: side).clipShape(.rect(cornerRadius: radius ?? side * 0.22))
    }
    private var profilePhoto: some View {
        Group {
            if let data = model.photo, let image = UIImage(data: data) { Image(uiImage: image).resizable().scaledToFill() }
            else { picture(model.profile.value?.storageImage("avatar", bucket: "avatars"), side: 96) }
        }.frame(width: 96, height: 96).clipShape(.rect(cornerRadius: 21))
            .overlay { RoundedRectangle(cornerRadius: 21).stroke(Color(white: 242/255), lineWidth: 5) }
    }
    private func row(_ copy: Copy, asset: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let asset {
                    if asset == "settings-profile" || asset == "settings-icon" || asset == "settings-terms" {
                        RoundedRectangle(cornerRadius: 7.5).fill(LinearGradient(colors: asset == "settings-profile" ? [Color(red: 1, green: 0.4, blue: 0.38), .orange] : [.blue, .cyan.opacity(0.4)], startPoint: .top, endPoint: .bottom))
                            .frame(width: 29, height: 29).overlay { if asset != "settings-terms" { Image(asset).resizable().scaledToFit().frame(width: 17, height: 20) } }
                    } else { Image(asset).resizable().scaledToFit().frame(width: 29, height: 29) }
                }
                CopyText(copy).font(ComponentStyle.rounded(17, .semibold)).frame(maxWidth: .infinity, alignment: .leading)
                Image("settings-arrow").resizable().frame(width: 24, height: 24)
            }.padding(.leading, 17).padding(.trailing, 12).frame(height: 53).background(.white).contentShape(.rect)
        }.buttonStyle(SettingsRowStyle()).foregroundStyle(.black).accessibilityLabel(copy.text)
    }
    private var userName: String { "@" + (model.profile.value?["name"].string ?? "") }
    // iOS の標準の設定画面と同じく、見出し（写真と名前）も行と一緒に流れる。名前が上に隠れたら、上の真ん中に名前を出す。
    // iOS の設定と同じく、見出し（写真と名前）も行と一緒に流れる。名前はスクロールの量に合わせて画面の上の真ん中へ滑らかに移り、
    // 上では太く大きくする。上の端は線でなく、背景のぼかしで分ける（オーナーの指示 2026-12-08）。
    private static let presenceWhite = Color.white.opacity(0.91)
    private static let photoTop: CGFloat = 149
    private static let nameTop: CGFloat = photoTop + 96 + 24
    private var settings: some View {
        GeometryReader { geo in
            let safeTop = SettingsScreens.safeTop
            let nameCenter = Self.nameTop + 16
            let topCenter = safeTop + 22
            let travel = nameCenter - topCenter
            let move = min(max((scrollOffset - (travel - 90)) / 90, 0), 1)
            let blur = min(max((scrollOffset - 10) / 50, 0), 1)
            ZStack(alignment: .top) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        VStack(alignment: .leading, spacing: 24) {
                            profilePhoto
                            Text(verbatim: userName).font(ComponentStyle.rounded(27, .heavy)).padding(.leading, 6).opacity(0).accessibilityHidden(true)
                        // 写真の上端は画面の上から 149。
                        }.padding(.leading, 26).padding(.top, Self.photoTop).accessibilityElement(children: .combine).accessibilityLabel(userName).accessibilityIdentifier("settings.me").riseIn(0)
                        VStack(spacing: 26) {
                            group {
                                row(Copy("txt.settings.profile"), asset: "settings-profile") { model.open(.profile_edit) }.accessibilityIdentifier("settings.act.profile")
                                separator
                                row(Copy("txt.settings.street_icon"), asset: "settings-icon") { model.open(.street_icon) }.accessibilityIdentifier("settings.act.street_icon")
                            }.riseIn(1)
                            group {
                                row(Copy("txt.settings.invite"), asset: "settings-invite") { model.open(.invite) }.accessibilityIdentifier("settings.act.invite")
                                separator
                                row(Copy("txt.settings.blocks"), asset: "settings-blocks") { openSafety("blocks") }.accessibilityIdentifier("settings.act.blocks")
                            }.riseIn(2)
                            group {
                                row(Copy("txt.settings.account"), asset: "settings-account") { openSafety("account") }.accessibilityIdentifier("settings.act.account")
                                if isOperator {
                                    separator
                                    row(Copy("txt.settings.operator"), asset: "settings-operator") { openOperator() }.accessibilityIdentifier("settings.act.operator")
                                }
                            }.riseIn(3)
                            group {
                                row(Copy("txt.settings.terms"), asset: "settings-terms") { external("terms") }.accessibilityIdentifier("settings.act.terms")
                                separator
                                row(Copy("txt.settings.privacy"), asset: "settings-account") { external("privacy") }.accessibilityIdentifier("settings.act.privacy")
                                separator
                                row(Copy("txt.settings.support"), asset: "settings-icon") { external("support") }.accessibilityIdentifier("settings.act.support")
                            }.riseIn(4)
                            group {
                                row(Copy("txt.common.logout"), asset: "settings-logout") { model.confirmingLogout = true }.accessibilityIdentifier("settings.act.logout")
                            }.riseIn(5)
                            status
                            // 下に DreamCloud のロゴと著作権。上に画面の高さの 1/8 をあける（オーナーの指示 2026-12-09）。
                            VStack(spacing: 10) {
                                Image("dreamcloud-logo").resizable().renderingMode(.template).frame(width: 147, height: 22)
                                Text(verbatim: "© 2026 DreamCloud").font(ComponentStyle.rounded(12, .medium))
                            }.foregroundStyle(Color(white: 168 / 255)).frame(maxWidth: .infinity)
                                .padding(.top, geo.size.height / 8 - 26)
                                .accessibilityElement(children: .ignore).accessibilityLabel(Text(verbatim: "DreamCloud © 2026 DreamCloud")).accessibilityIdentifier("settings.brand")
                        }.padding(.horizontal, 25).padding(.top, 16).padding(.bottom, 20)
                    }.background(alignment: .top) { pink.frame(height: 1000 + Self.photoTop + 48).offset(y: -1000) }
                }
                .ignoresSafeArea(edges: .top)
                .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, value in scrollOffset = value }
                .background(Color(white: 246/255))
                // 上の端：線を引かず、後ろをぼかす（下へ向かって薄くする）。
                TopBlurBand(solid: safeTop + 22).opacity(blur).ignoresSafeArea(edges: .top)
                // 名前（中の名前の場所から、上の真ん中へ）。
                Text(verbatim: userName).font(ComponentStyle.rounded(27 - 5 * move, .heavy)).lineLimit(1).fixedSize()
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { nameWidth = $0 }
                    .position(x: 32 + nameWidth / 2 + (geo.size.width / 2 - 32 - nameWidth / 2) * move, y: max(topCenter, nameCenter - scrollOffset))
                    .ignoresSafeArea(edges: .top)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }.toolbar(.hidden, for: .navigationBar).accessibilityIdentifier("settings")
    }
    static var safeTop: CGFloat {
        (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.keyWindow?.safeAreaInsets.top ?? 59
    }
    private func group<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }.background(.white).clipShape(.rect(cornerRadius: 25))
    }
    private var separator: some View {
        Rectangle().fill(Color(white: 0.9)).frame(height: 0.5).padding(.horizontal, 14)
    }
    private func external(_ kind: String) { Task { if let url = await model.externalURL(kind) { openURL(url) } } }
    private var profile: some View {
        ScrollView {
            VStack(spacing: 0) {
                profilePhoto.accessibilityIdentifier("profile_edit.avatar").padding(.top, 149)
                Button { picking = true } label: { CopyText(Copy("txt.profile.change_photo")).font(ComponentStyle.rounded(19, .semibold)) }
                    .foregroundStyle(purple).padding(.top, 20).disabled(model.busy).accessibilityIdentifier("profile_edit.act.pick")
                TextField(Copy("txt.profile.name_placeholder").text, text: $model.name, prompt: Text(Copy("txt.profile.name_placeholder").text).foregroundStyle(Color(white: 168 / 255))).font(ComponentStyle.rounded(17, .semibold)).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .padding(.horizontal, 18).frame(height: 53).background(.white, in: .capsule).padding(.horizontal, 25).padding(.top, 35)
                    .disabled(model.busy).accessibilityLabel(Copy("txt.profile.name_placeholder").text).accessibilityIdentifier("profile_edit.act.name")
            }
        }.accessibilityIdentifier("profile_edit")
    }
    private var street: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 0) {
                    // モック7「city pool icon」に合わせる（気配の吹き出しは丸い尾、写真は外52pt、少しずつ上下にずらす）。
                    ZStack(alignment: .topLeading) {
                        HStack(spacing: -23.5) {
                            ForEach(1...3, id: \.self) { index in Image("icon-art-\(index)").resizable().scaledToFill().frame(width: 48, height: 48).clipShape(.circle).overlay { Circle().stroke(.white.opacity(0.65), lineWidth: 4) }.offset(y: [0, -9, 5][index - 1]) }
                        }.offset(y: 52)
                        CurvedBubble(color: Self.presenceWhite) {
                            CopyText(Copy("txt.map.presence_label", "3")).font(ComponentStyle.rounded(18, .medium))
                                .foregroundStyle(LinearGradient(colors: [Color(red: 0.36, green: 0.55, blue: 0.94), Color(red: 0.45, green: 0.66, blue: 0.97)], startPoint: .top, endPoint: .bottom))
                        }.fixedSize().offset(x: 76)
                    }.frame(width: 260, height: 110, alignment: .topLeading).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 47).padding(.top, 108)
                    CopyText(Copy("txt.settings.street_icon")).font(ComponentStyle.rounded(29, .heavy)).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 23).padding(.top, 21)
                    Button { picking = true } label: {
                        HStack(spacing: 10) {
                            picture(model.icon.value?.storageImage("contribution", bucket: "street-icons"), side: 29).accessibilityIdentifier("street_icon.mine")
                            CopyText(Copy("txt.icon.replace")).font(ComponentStyle.rounded(17, .regular)).frame(maxWidth: .infinity, alignment: .leading)
                            Image("settings-arrow").resizable().frame(width: 24, height: 24)
                        }.padding(.horizontal, 17).frame(height: 53).background(.white, in: .capsule)
                    }.buttonStyle(.plain).disabled(model.busy).padding(.horizontal, 25).padding(.top, 11).accessibilityIdentifier("street_icon.act.replace")
                    picture(model.icon.value?.storageImage("today", bucket: "street-icons"), side: 127, fallback: true, radius: 22)
                        .padding(8).background(.white, in: .rect(cornerRadius: 30)).shadow(color: .black.opacity(0.08), radius: 10, y: 5).accessibilityIdentifier("street_icon.today")
                        .overlay(alignment: .topLeading) {
                            CurvedBubble(shadow: true) { CopyText(Copy("txt.icon.today")).font(ComponentStyle.rounded(20.6, .regular)) }
                                .fixedSize().offset(x: 97, y: -21)
                        }.padding(.top, 108)
                    Spacer(minLength: 24)
                    CopyText(Copy("txt.icon.pool_note")).font(ComponentStyle.rounded(13, .regular)).foregroundStyle(.gray).multilineTextAlignment(.center).padding(.horizontal, 30).padding(.bottom, 36).accessibilityIdentifier("street_icon.note")
                }.frame(minHeight: geo.size.height)
            }
        }.accessibilityIdentifier("street_icon")
    }
    private var invite: some View {
        VStack(spacing: 0) {
            SettingsTitle(copy: Copy("txt.settings.invite"))
            // 残りの数は、見出しのすぐ下に QR の緑の pill で出す（オーナーの指示 2026-12-08）。
            if !model.qrUnavailable {
                CopyText(Copy("txt.invite.remaining_format", String(Int(model.invites.value?["remaining"].number ?? 0)))).font(ComponentStyle.rounded(13, .semibold)).foregroundStyle(.white.opacity(0.8))
                    .padding(.horizontal, 12).frame(height: 26).background(InviteQR.green, in: .capsule).accessibilityIdentifier("invite.remaining")
            }
            if model.qrUnavailable {
                AuthButton(copy: Copy("txt.common.retry")) { Task { await model.refresh() } }
                    .frame(width: 196).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
            // 履歴は出さず（オーナーの決定 2026-12-08）、QR を残りの高さの真ん中に置いて見やすくする。
            VStack(spacing: 0) {
                Spacer(minLength: 16)
                ZStack {
                    if let current = model.current, let code = current["code"].string {
                        InviteQRView(code: code)
                            .accessibilityIdentifier("invite.qr")
                    } else { Color.clear.accessibilityIdentifier("invite.st.no_current") }
                }.frame(height: InviteQR.displaySide)
                if model.current != nil {
                    InviteExpiryBar(fraction: model.expiryFraction).padding(.top, 14)
                }
                if let current = model.current {
                    Button { Task { await model.issue(id: current["id"].string) } } label: { CopyText(model.limited ? model.limitCopy : Copy("txt.invite.reissue")).font(ComponentStyle.rounded(16, .semibold)).foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 50).multilineTextAlignment(.center).contentShape(.capsule) }
                        .buttonStyle(.plain).glassSurface(.regular.tint(green).interactive().asButton(), in: .capsule).frame(width: model.limited ? 300 : 196).padding(.top, 32).disabled(model.issueDisabled).accessibilityIdentifier("invite.act.reissue").modifier(OptionalIdentifier(identifier: model.limited ? "invite.st.limit" : nil))
                    CopyText(Copy("txt.invite.expires_format", SettingsPresentation.date(current["expires_at"]))).font(ComponentStyle.rounded(13)).foregroundStyle(Color(white: 0.76)).padding(.top, 8).accessibilityIdentifier("invite.expires")
                } else if model.invites.value != nil {
                    Button { Task { await model.issue() } } label: { CopyText(model.limited ? model.limitCopy : Copy("txt.invite.issue")).font(ComponentStyle.rounded(17, .semibold)).foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 50).multilineTextAlignment(.center).contentShape(.capsule) }
                        .buttonStyle(.plain).glassSurface(.regular.tint(green).interactive().asButton(), in: .capsule).frame(width: model.limited ? 300 : 196).padding(.top, 53).disabled(model.issueDisabled).accessibilityIdentifier("invite.act.issue").modifier(OptionalIdentifier(identifier: model.limited ? "invite.st.limit" : nil))
                }
                Group {
                    if model.paused { CopyText(Copy("txt.invite.paused")).accessibilityIdentifier("invite.st.paused") }
                    else { EmptyView() }
                }.font(ComponentStyle.rounded(14, .semibold)).foregroundStyle(.gray).frame(minHeight: 32).padding(.top, 13)
                Spacer(minLength: 16)
                // 上の見出しと残りの数の高さだけ下もあけて、QR を画面の真ん中に寄せる（下のタブのバーの場所は空いている）。
                Color.clear.frame(height: max(0, ComponentStyle.screenTop + 48 + 26 - ComponentStyle.tabHeight))
            }.frame(maxWidth: .infinity).padding(.horizontal, 25)
                .background(alignment: .bottomTrailing) { Image("home-cloud").resizable().frame(width: 363, height: 247).offset(x: 115, y: -20).accessibilityHidden(true) }
            }
        }.accessibilityIdentifier("invite")
    }
    // 下のページの知らせは、戻るボタンと見出しのすぐ下の真ん中に出す（オーナーの指示 2026-12-08）。
    @ViewBuilder private var pageToast: some View {
        Group {
            if model.busy { Toast(copy: Copy("txt.common.saving"), light: true) }
            else if let message = model.message { Toast(copy: message, light: true) }
            // 招待の QR が読めないときは、ページの真ん中の「再試行」だけにする（前の中身を出さない）。
            else if shown == .invite && model.qrUnavailable { EmptyView() }
            else if model.load.stateKey == "st.offline" { Toast(copy: Copy("txt.common.offline_read"), retry: { Task { await model.refresh() } }, light: true) }
            else if model.load.stateKey == "st.error" {
                if shown == .invite { Toast(copy: Copy("txt.common.failed"), light: true) }
                else { Toast(copy: Copy("txt.common.failed"), retry: { Task { await model.refresh() } }, light: true) }
            } else if model.load.stateKey == "st.loading" { ProgressView() }
        }.accessibilityIdentifier(model.load.stateKey)
            .modifier(OptionalIdentifier(identifier: shown == .profile_edit && model.result == "saved" ? "profile_edit.st.saved" : nil))
            .modifier(OptionalIdentifier(identifier: shown == .profile_edit && model.result == "taken" ? "profile_edit.st.taken" : nil))
            .modifier(OptionalIdentifier(identifier: shown == .profile_edit && model.result == "invalid" ? "profile_edit.st.invalid" : nil))
            .modifier(OptionalIdentifier(identifier: shown == .profile_edit && model.result == "upload_failed" ? "profile_edit.st.upload_failed" : nil))
            .modifier(OptionalIdentifier(identifier: shown == .street_icon && model.busy ? "street_icon.st.uploading" : nil))
            .modifier(OptionalIdentifier(identifier: shown == .street_icon && model.result == "failed" ? "street_icon.st.failed" : nil))
    }
    private var status: some View {
        VStack(spacing: 8) {
            if model.busy { CopyText(Copy("txt.common.saving")) }
            if let message = model.message { CopyText(message) }
            if model.load.stateKey == "st.loading" { ProgressView() }
            if model.load.stateKey == "st.offline" { CopyText(Copy("txt.common.offline_read")) }
            if model.load.stateKey == "st.error" {
                if model.screen == .invite { CopyText(Copy("txt.common.failed")) }
                else { Button { Task { await model.refresh() } } label: { CopyText(Copy("txt.common.failed")) } }
            }
        }.font(ComponentStyle.rounded(14, .semibold)).foregroundStyle(.gray).multilineTextAlignment(.center).padding(.horizontal, 30).accessibilityIdentifier(model.load.stateKey)
    }
}

// Home のチケットから開く招待の画面（オーナーの添付の画像 2026-12-08 に合わせる）。
// ピンクの背景はチケットが広がったもの（入れ物が描く）。ここは中身だけを描く。タブのバーは出さず、右上の × で閉じる。
enum TicketInviteStyle {
    static let side: CGFloat = 303
    static let scale = side / InviteQR.displaySide
    static var background: some View {
        ZStack {
            LinearGradient(stops: [
                .init(color: Color(red: 1, green: 89/255, blue: 97/255), location: 0),
                .init(color: Color(red: 251/255, green: 131/255, blue: 156/255), location: 0.3),
                .init(color: Color(red: 248/255, green: 177/255, blue: 205/255), location: 0.6),
                .init(color: Color(red: 244/255, green: 211/255, blue: 234/255), location: 1)], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [.white.opacity(0.6), .white.opacity(0)], center: .bottom, startRadius: 0, endRadius: 360)
        }
    }
}
struct TicketInviteScreen: View {
    @Bindable var model: SettingsPresentation
    let close: () -> Void
    private var remaining: String { String(Int(model.invites.value?["remaining"].number ?? 0)) }
    // 添付の画像（2026-12-08、2枚目）から測った色と寸法（画面の幅 393 のとき）。
    private static let red = InviteQR.pinkInk
    private static let chip = InviteQR.pinkInk
    private static let expires = InviteQR.pinkInk
    private var qrRadius: CGFloat { 22.477 * InviteQR.displaySide / InviteQR.renderedSide * TicketInviteStyle.scale }
    var body: some View {
        ZStack(alignment: .top) {
            if model.qrUnavailable {
                AuthButton(copy: Copy("txt.common.retry")) { Task { await model.refresh() } }
                    .frame(width: 196).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 0) {
                    // QR：台は Liquid Glass（触ると伸びて大きくなる）。
                    ZStack {
                        if let code = model.current?["code"].string {
                            Color.clear.contentShape(.rect(cornerRadius: qrRadius, style: .continuous)).glassSurface(.clear.interactive(), in: .rect(cornerRadius: qrRadius, style: .continuous))
                            InviteQRView(code: code, glass: true).scaleEffect(TicketInviteStyle.scale).allowsHitTesting(false)
                                .accessibilityIdentifier("invite.qr")
                        } else {
                            Button { Task { await model.issue() } } label: {
                                CopyText(model.limited ? model.limitCopy : Copy("txt.invite.issue")).font(ComponentStyle.rounded(17, .semibold)).foregroundStyle(Self.red)
                                    .multilineTextAlignment(.center).padding(.horizontal, 20).frame(minHeight: 48).contentShape(.capsule)
                            }.buttonStyle(.plain).glassSurface(.clear.interactive().asButton(), in: .capsule).disabled(model.issueDisabled)
                                .accessibilityIdentifier("invite.act.issue").modifier(OptionalIdentifier(identifier: model.limited ? "invite.st.limit" : nil))
                        }
                    }.frame(width: TicketInviteStyle.side, height: TicketInviteStyle.side).modifier(GlassTouch())
                    // QR の下：残りの数と再発行（Liquid Glass）。
                    if let current = model.current {
                        Button { Task { await model.issue(id: current["id"].string) } } label: {
                            HStack(spacing: 12) {
                                CopyText(Copy("txt.invite.remaining_format", remaining)).font(ComponentStyle.rounded(15, .bold)).foregroundStyle(.white)
                                    .padding(.horizontal, 10).frame(height: 28).background(Self.chip, in: .capsule).accessibilityIdentifier("invite.remaining")
                                CopyText(model.limited ? model.limitCopy : Copy("txt.invite.reissue")).font(ComponentStyle.rounded(17, .semibold)).foregroundStyle(Self.red).lineLimit(1)
                            }.padding(.leading, 10).padding(.trailing, 20).frame(height: 48).contentShape(.capsule)
                        }.buttonStyle(.plain).glassSurface(.clear.interactive().asButton(), in: .capsule).modifier(GlassTouch()).disabled(model.issueDisabled)
                            .accessibilityIdentifier("invite.act.reissue").modifier(OptionalIdentifier(identifier: model.limited ? "invite.st.limit" : nil))
                            .padding(.top, 42)
                    }
                    if model.paused {
                        CopyText(Copy("txt.invite.paused")).font(ComponentStyle.rounded(14, .semibold)).foregroundStyle(Self.expires).padding(.top, 13).accessibilityIdentifier("invite.st.paused")
                    }
                    Spacer(minLength: 0)
                    // 下：期限と、期限の目盛り。
                    if let current = model.current {
                        CopyText(Copy("txt.invite.expires_format", SettingsPresentation.date(current["expires_at"]))).font(ComponentStyle.rounded(13, .medium)).foregroundStyle(Self.expires)
                            .accessibilityIdentifier("invite.expires")
                        InviteExpiryBar(fraction: model.expiryFraction, glass: true).padding(.top, 8)
                    }
                }.frame(maxWidth: .infinity).padding(.top, 246).padding(.bottom, 63)
            }
            // 上：真ん中に見出し、右に閉じる（Liquid Glass）。
            ZStack {
                CopyText(Copy("txt.settings.invite")).font(ComponentStyle.rounded(19, .bold)).foregroundStyle(.white)
                HStack {
                    Spacer(minLength: 0)
                    Button(action: close) { Image(systemName: "xmark").font(.system(size: 18, weight: .semibold)).foregroundStyle(.white).frame(width: 41, height: 41).contentShape(.circle) }
                        .buttonStyle(.plain).glassSurface(.clear.interactive().asButton(), in: .circle).modifier(GlassTouch())
                        .accessibilityLabel(Copy("txt.common.close").text).accessibilityIdentifier("invite.act.back")
                }.padding(.trailing, 25)
            }.frame(height: 41).padding(.top, 76)
            if model.busy || model.message != nil {
                Group {
                    if model.busy { Toast(copy: Copy("txt.common.saving"), light: true) }
                    else if let message = model.message { Toast(copy: message, light: true) }
                }.padding(.top, 130).padding(.horizontal, 16)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity).ignoresSafeArea().preferredColorScheme(.light).accessibilityIdentifier("invite")
    }
}

// 中身に安全域を渡さない入れ物。縮めて動かす途中で上の安全域に触れても、中身の配置が変わらない（跳ばない）。
struct SafeAreaFree<Content: View>: UIViewControllerRepresentable {
    let content: Content
    func makeUIViewController(context: Context) -> UIHostingController<Content> {
        let controller = UIHostingController(rootView: content)
        controller.safeAreaRegions = []
        controller.view.backgroundColor = .clear
        return controller
    }
    func updateUIViewController(_ controller: UIHostingController<Content>, context: Context) { controller.rootView = content }
}

// Home のチケットから招待の画面へ（と、その逆）。start はチケットの画面上の枠、expanded で全画面へ広がる。
// 押した時点でチケットは消え、その枠から招待の画面が（縦横の比を保って）大きくなりながら濃くなる（オーナーの指示 2026-12-08）。
struct TicketMorph: View {
    let settings: SettingsPresentation
    let start: CGRect
    let expanded: Bool
    var reveal: Double = 0
    // 戻るとき、背景のピンクをチケットの色へ少しずつ変える（0〜1）。
    var tint: Double = 0
    let remaining: Int?
    let close: () -> Void
    var body: some View {
        GeometryReader { geo in
            let screen = CGRect(origin: .zero, size: geo.size)
            let origin = geo.frame(in: .global).origin
            let from = start.offsetBy(dx: -origin.x, dy: -origin.y)
            let rect = expanded ? screen : from
            let radius: CGFloat = expanded ? 0 : 16
            ZStack(alignment: .topLeading) {
                // 背景は画像の色そのまま（灰色の混ざるガラスを重ねない。オーナーの指示 2026-12-08）。
                // 戻るとき、背景はチケットの色へ変わる。右の半券の所は、チケットの中身と一緒に Home の地の色へ変え、本物のチケットと同じ見え方で終わる。
                TicketInviteStyle.background.overlay { InviteTicket.color.opacity(tint) }
                    .overlay(alignment: .trailing) { Color(white: 242/255).frame(width: 72).opacity(reveal) }
                    .frame(width: rect.width, height: rect.height).position(x: rect.midX, y: rect.midY)
                SafeAreaFree(content: TicketInviteScreen(model: settings, close: close))
                    .frame(width: screen.width, height: screen.height)
                    // 置き場所は画面いっぱいのまま、絵だけを縮めて動かす（配置で動かすと、上の安全域を越えたところで中身の配置が変わって跳ぶ）。
                    .visualEffect { [scale = min(rect.width / max(screen.width, 1), rect.height / max(screen.height, 1)), dx = rect.midX - screen.midX, dy = rect.midY - screen.midY] content, _ in
                        content.scaleEffect(scale).offset(x: dx, y: dy)
                    }.opacity(expanded ? 1 : 0)
                // 戻るとき、全画面に引き延ばしたチケットを縮めながら濃くしていき、そのまま Home のチケットに替わる（オーナーの指示 2026-12-08）。
                // 枠と同じ大きさに置く（縮めて伸ばすのでなく、枠の形のまま。角の丸みは円のまま）。
                if let remaining {
                    InviteTicket(remaining: remaining, identified: false, height: rect.height).frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY).opacity(reveal).allowsHitTesting(false)
                }
            }.frame(width: screen.width, height: screen.height)
                .mask { RoundedRectangle(cornerRadius: radius, style: .continuous).frame(width: rect.width, height: rect.height).position(x: rect.midX, y: rect.midY) }
        }.ignoresSafeArea()
    }
}
