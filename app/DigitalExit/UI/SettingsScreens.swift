import SwiftUI

struct SettingsScreens: View {
    @Bindable var model: SettingsPresentation
    var isOperator = false
    var openOperator: () -> Void = {}
    var openSafety: (String) -> Void = { _ in }
    let back: () -> Void
    var bottomBar: AnyView
    @State private var picking = false
    @State private var titleShown = false
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    private let pink = Color(red: 1, green: 206/255, blue: 221/255)
    private let purple = Color(red: 203/255, green: 48/255, blue: 224/255)
    private let green = Color(red: 38/255, green: 195/255, blue: 76/255)
    // 下のページ（プロフィール・街のアイコン・招待・ブロック・アカウント）は、標準の NavigationStack の push で開く（右から入り、左の端から戻れる）。
    // プロフィールは、設定の上の写真からズームで開く。見た目（独自の戻るボタン・背景）は今のまま。
    var safetyPage: Binding<String?> = .constant(nil)
    var safetyContent: (String) -> AnyView = { _ in AnyView(EmptyView()) }
    @Namespace private var zoom
    // 戻る動きの間も、閉じたページを描き続ける。
    @State private var lastScreen: SettingsPresentation.Screen = .settings
    @State private var lastSafety = ""
    private var shown: SettingsPresentation.Screen { model.screen == .settings ? lastScreen : model.screen }
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                VStack(spacing: 0) {
                    NavigationStack {
                        settings
                            .navigationDestination(isPresented: Binding(get: { model.screen != .settings }, set: { if !$0, model.screen != .settings { back() } })) {
                                page.modifier(ZoomFrom(active: shown == .profile_edit, id: "settings.photo", namespace: zoom))
                            }
                            .navigationDestination(isPresented: Binding(get: { safetyPage.wrappedValue != nil }, set: { if !$0 { safetyPage.wrappedValue = nil } })) {
                                safetyContent(safetyPage.wrappedValue ?? lastSafety).ignoresSafeArea().toolbar(.hidden, for: .navigationBar)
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
        }.ignoresSafeArea().preferredColorScheme(.light)
            .sheet(isPresented: $picking) { SquarePhotoPicker { value in picking = false; Task { await model.selectedPhoto(value) } }.ignoresSafeArea() }
            .task(id: model.screen) { await model.refresh() }
            .onChange(of: model.screen, initial: true) { _, value in if value != .settings { lastScreen = value } }
            .onChange(of: safetyPage.wrappedValue, initial: true) { _, value in if let value { lastSafety = value } }
            .onChange(of: phase) { _, value in if value == .active { Task { await model.refresh() } } }
    }
    private var page: some View {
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
                        .buttonStyle(.plain).glassEffect(.regular, in: .circle).foregroundStyle(.black)
                        .accessibilityLabel(Copy("txt.common.back").text)
                        .modifier(OptionalIdentifier(identifier: shown == .profile_edit ? "profile_edit.act.back" : nil))
                        .modifier(OptionalIdentifier(identifier: shown == .street_icon ? "street_icon.act.back" : nil))
                        .modifier(OptionalIdentifier(identifier: shown == .invite ? "invite.act.back" : nil))
                    Spacer()
                    if shown == .profile_edit {
                        Button { Task { await model.saveProfile() } } label: { Image(systemName: "checkmark").font(.system(size: 24)).frame(width: 49, height: 49) }
                            .buttonStyle(.plain).foregroundStyle(.white).glassEffect(.regular.tint(purple), in: .circle).disabled(model.busy || model.profile.value == nil)
                            .accessibilityLabel(Copy("txt.common.save").text).accessibilityIdentifier("profile_edit.act.save")
                    }
                }.padding(.horizontal, 23).padding(.top, 62)
            }
        }.ignoresSafeArea().toolbar(.hidden, for: .navigationBar)
    }
    private func picture(_ path: StorageImage?, side: CGFloat, fallback: Bool = false) -> some View {
        Group {
            if let path, let image = model.images[path] { Image(uiImage: image).resizable().scaledToFill() }
            else if fallback { DefaultStreetIcon.image.resizable().scaledToFill() }
            else { Color(white: 0.88) }
        }.frame(width: side, height: side).clipShape(.rect(cornerRadius: side * 0.22))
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
            }.padding(.leading, 17).padding(.trailing, 12).frame(height: 53).background(.white)
        }.buttonStyle(.plain).foregroundStyle(.black).accessibilityLabel(copy.text)
    }
    private var userName: String { "@" + (model.profile.value?["name"].string ?? "") }
    // iOS の標準の設定画面と同じく、見出し（写真と名前）も行と一緒に流れる。名前が上に隠れたら、上の真ん中に名前を出す。
    private var settings: some View {
        Group {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 24) {
                        profilePhoto.matchedTransitionSource(id: "settings.photo", in: zoom)
                        Text(verbatim: userName).font(ComponentStyle.rounded(27, .heavy)).padding(.leading, 6)
                    // 写真の上端は画面の上から 149（上のバーの下端から 43）。
                    }.padding(.leading, 26).padding(.top, 43).accessibilityIdentifier("settings.me")
                VStack(spacing: 26) {
                    VStack(spacing: 0) {
                        row(Copy("txt.settings.profile"), asset: "settings-profile") { model.open(.profile_edit) }.accessibilityIdentifier("settings.act.profile")
                        row(Copy("txt.settings.street_icon"), asset: "settings-icon") { model.open(.street_icon) }.accessibilityIdentifier("settings.act.street_icon")
                    }.clipShape(.rect(cornerRadius: 25))
                    VStack(spacing: 0) {
                        row(Copy("txt.settings.invite"), asset: "settings-invite") { model.open(.invite) }.accessibilityIdentifier("settings.act.invite")
                        row(Copy("txt.settings.blocks"), asset: "settings-blocks") { openSafety("blocks") }.accessibilityIdentifier("settings.act.blocks")
                    }.clipShape(.rect(cornerRadius: 25))
                    VStack(spacing: 0) {
                        row(Copy("txt.settings.account"), asset: "settings-account") { openSafety("account") }.accessibilityIdentifier("settings.act.account")
                        if isOperator { row(Copy("txt.settings.operator"), asset: "settings-operator") { openOperator() }.accessibilityIdentifier("settings.act.operator") }
                    }.clipShape(.rect(cornerRadius: 25))
                    VStack(spacing: 0) {
                        row(Copy("txt.settings.terms"), asset: "settings-terms") { external("terms") }.accessibilityIdentifier("settings.act.terms")
                        row(Copy("txt.settings.privacy"), asset: "settings-account") { external("privacy") }.accessibilityIdentifier("settings.act.privacy")
                        row(Copy("txt.settings.support"), asset: "settings-icon") { external("support") }.accessibilityIdentifier("settings.act.support")
                    }.clipShape(.rect(cornerRadius: 25))
                    row(Copy("txt.common.logout"), asset: "settings-logout") { model.confirmingLogout = true }.accessibilityIdentifier("settings.act.logout").clipShape(.rect(cornerRadius: 25))
                    status
                }.padding(.horizontal, 25).padding(.top, 16).padding(.bottom, 20)
                }.background(alignment: .top) { pink.frame(height: 84 + 1000).offset(y: -1000) }
            }
                .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 150 } action: { _, shown in
                    withAnimation(.easeInOut(duration: 0.2)) { titleShown = shown }
                }
                .background(Color(white: 246/255))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        Text(verbatim: userName).font(ComponentStyle.rounded(17, .semibold)).opacity(titleShown ? 1 : 0)
                            .accessibilityHidden(!titleShown)
                    }
                }
        }.accessibilityIdentifier("settings")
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
                status.padding(.top, 26)
                    .modifier(OptionalIdentifier(identifier: model.result == "saved" ? "profile_edit.st.saved" : nil))
                    .modifier(OptionalIdentifier(identifier: model.result == "taken" ? "profile_edit.st.taken" : nil))
                    .modifier(OptionalIdentifier(identifier: model.result == "invalid" ? "profile_edit.st.invalid" : nil))
                    .modifier(OptionalIdentifier(identifier: model.result == "upload_failed" ? "profile_edit.st.upload_failed" : nil))
            }
        }.accessibilityIdentifier("profile_edit")
    }
    private var street: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 0) {
                    ZStack(alignment: .topLeading) {
                        HStack(spacing: -28) {
                            ForEach(1...3, id: \.self) { index in Image("icon-art-\(index)").resizable().scaledToFill().frame(width: 53, height: 53).clipShape(.circle).overlay { Circle().stroke(.white.opacity(0.65), lineWidth: 4) }.offset(y: index == 2 ? -8 : 0) }
                        }.offset(y: 53)
                        TriangleBubble(color: .white.opacity(0.91)) {
                            CopyText(Copy("txt.map.presence_label", "3")).font(ComponentStyle.rounded(19)).foregroundStyle(.blue.opacity(0.65))
                        }.offset(x: 73)
                    }.frame(width: 233, height: 110, alignment: .topLeading).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 47).padding(.top, 108)
                    CopyText(Copy("txt.settings.street_icon")).font(ComponentStyle.rounded(29, .heavy)).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 23).padding(.top, 21)
                    Button { picking = true } label: {
                        HStack(spacing: 10) {
                            picture(model.icon.value?.storageImage("contribution", bucket: "street-icons"), side: 29).accessibilityIdentifier("street_icon.mine")
                            CopyText(Copy("txt.icon.replace")).font(ComponentStyle.rounded(17, .semibold)).frame(maxWidth: .infinity, alignment: .leading)
                            Image("settings-arrow").resizable().frame(width: 24, height: 24)
                        }.padding(.horizontal, 17).frame(height: 53).background(.white, in: .capsule)
                    }.buttonStyle(.plain).disabled(model.busy).padding(.horizontal, 25).padding(.top, 11).accessibilityIdentifier("street_icon.act.replace")
                    ZStack(alignment: .topTrailing) {
                        picture(model.icon.value?.storageImage("today", bucket: "street-icons"), side: 124, fallback: true)
                            .overlay { RoundedRectangle(cornerRadius: 27).stroke(.white, lineWidth: 9) }.shadow(color: .black.opacity(0.1), radius: 8, y: 5).accessibilityIdentifier("street_icon.today")
                        VStack(alignment: .leading, spacing: 0) {
                            CurvedBubble {
                                CopyText(Copy("txt.icon.today")).font(ComponentStyle.rounded(20.6, .medium))
                            }
                        }.offset(x: 100, y: -30)
                    }.padding(.top, 119)
                    status.padding(.top, 40)
                        .modifier(OptionalIdentifier(identifier: model.busy ? "street_icon.st.uploading" : nil))
                        .modifier(OptionalIdentifier(identifier: model.result == "failed" ? "street_icon.st.failed" : nil))
                    Spacer(minLength: 24)
                    CopyText(Copy("txt.icon.pool_note")).font(ComponentStyle.rounded(13, .semibold)).foregroundStyle(.gray).multilineTextAlignment(.center).padding(.horizontal, 30).padding(.bottom, 36).accessibilityIdentifier("street_icon.note")
                }.frame(minHeight: geo.size.height)
            }
        }.accessibilityIdentifier("street_icon")
    }
    private var invite: some View {
        VStack(spacing: 0) {
            CopyText(Copy("txt.settings.invite")).font(ComponentStyle.rounded(17, .semibold)).padding(.leading, 60).frame(height: 54).padding(.top, 62)
            if model.qrUnavailable {
                AuthButton(copy: Copy("txt.common.retry")) { Task { await model.refresh() } }
                    .frame(width: 196).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
            ScrollView {
                VStack(spacing: 0) {
                    ZStack {
                        if let current = model.current, let code = current["code"].string {
                            InviteQRView(code: code)
                                .accessibilityIdentifier("invite.qr")
                        } else { Color.clear.accessibilityIdentifier("invite.st.no_current") }
                    }.frame(height: InviteQR.displaySide).padding(.top, 55)
                    if model.current != nil {
                        InviteExpiryBar(fraction: model.expiryFraction).padding(.top, 14)
                    }
                    CopyText(Copy("txt.invite.remaining_format", String(Int(model.invites.value?["remaining"].number ?? 0)))).font(ComponentStyle.rounded(17, .semibold)).foregroundStyle(green).padding(.top, model.current == nil ? 24 : 8).accessibilityIdentifier("invite.remaining")
                    if let current = model.current {
                        Button { Task { await model.issue(id: current["id"].string) } } label: { CopyText(model.limited ? model.limitCopy : Copy("txt.invite.reissue")).font(ComponentStyle.rounded(17, .semibold)).frame(maxWidth: .infinity).multilineTextAlignment(.center) }
                            .buttonStyle(.glassProminent).controlSize(.large).tint(green).frame(width: model.limited ? 300 : 196).padding(.top, 3).disabled(model.issueDisabled).accessibilityIdentifier("invite.act.reissue").modifier(OptionalIdentifier(identifier: model.limited ? "invite.st.limit" : nil))
                        CopyText(Copy("txt.invite.expires_format", SettingsPresentation.date(current["expires_at"]))).font(ComponentStyle.rounded(13)).foregroundStyle(Color(white: 0.76)).padding(.top, 8).accessibilityIdentifier("invite.expires")
                    } else if model.invites.value != nil {
                        Button { Task { await model.issue() } } label: { CopyText(model.limited ? model.limitCopy : Copy("txt.invite.issue")).font(ComponentStyle.rounded(17, .semibold)).frame(maxWidth: .infinity).multilineTextAlignment(.center) }
                            .buttonStyle(.glassProminent).controlSize(.large).tint(green).frame(width: model.limited ? 300 : 196).padding(.top, 29).disabled(model.issueDisabled).accessibilityIdentifier("invite.act.issue").modifier(OptionalIdentifier(identifier: model.limited ? "invite.st.limit" : nil))
                        Color.clear.frame(height: 23)
                    } else { Color.clear.frame(height: 101) }
                    Group {
                        if model.paused { CopyText(Copy("txt.invite.paused")).accessibilityIdentifier("invite.st.paused") }
                        else if model.limited { EmptyView() }
                        else { status }
                    }.font(ComponentStyle.rounded(14, .semibold)).foregroundStyle(.gray).frame(minHeight: 32).padding(.top, 13)
                    CopyText(Copy("txt.invite.history_title")).font(ComponentStyle.rounded(23, .semibold)).foregroundStyle(Color(white: 0.76)).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 21).padding(.bottom, 10)
                    if model.history.isEmpty { CopyText(Copy("txt.invite.history_empty")).accessibilityIdentifier("invite.history.st.empty") }
                    else {
                        List {
                            ForEach(Array(model.history.enumerated()), id: \.offset) { _, row in
                                historyRow(row)
                                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                        if SettingsPresentation.canRevoke(row) {
                                            Button(role: .destructive) { model.askRevoke(row) } label: { CopyText(Copy("txt.invite.revoke")) }
                                                .accessibilityIdentifier("invite.history.row.act.revoke")
                                        }
                                    }
                            }
                        }.listStyle(.plain).scrollDisabled(true).scrollContentBackground(.hidden)
                            .environment(\.defaultMinListRowHeight, 44)
                            .frame(height: CGFloat(model.history.count) * 44).clipShape(.rect(cornerRadius: 16))

                    }
                }.padding(.horizontal, 25).padding(.bottom, 20)
            }.background(alignment: .topTrailing) { Image("home-cloud").resizable().frame(width: 363, height: 247).offset(x: 115, y: 299).accessibilityHidden(true) }
            }
        }.accessibilityIdentifier("invite")
    }
    func historyRow(_ row: JSONValue) -> some View {
        HStack(alignment: .center, spacing: 4) {
            if row["recipient"] != .null {
                Text(verbatim: row["recipient"]["withdrawn"].bool ? Copy("txt.common.withdrawn_person").text : "@" + (row["recipient"]["name"].string ?? ""))
                    .accessibilityIdentifier("invite.history.row.recipient")
                Text(verbatim: "→").accessibilityHidden(true)
            }
            CopyText(SettingsPresentation.stateCopy(row["state"].string ?? "")).accessibilityIdentifier("invite.history.row.state")
            Spacer(minLength: 4)
            if SettingsPresentation.canReissue(row) {
                Button { Task { await model.issue(id: row["id"].string) } } label: { CopyText(Copy("txt.invite.reissue")).font(.system(size: 13)).frame(width: 105, height: 32) }
                    .buttonStyle(.borderless).foregroundStyle(.blue).disabled(model.issueDisabled).accessibilityIdentifier("invite.history.row.act.reissue")
            }
        }.font(ComponentStyle.rounded(15, .semibold)).foregroundStyle(.black).frame(height: 44).background(.white).disabled(model.busy)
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

private struct ZoomFrom: ViewModifier {
    let active: Bool; let id: String; let namespace: Namespace.ID
    func body(content: Content) -> some View {
        if active { content.navigationTransition(.zoom(sourceID: id, in: namespace)) } else { content }
    }
}
