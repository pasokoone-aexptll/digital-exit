import SwiftUI

struct CodeBoxes: View {
    @Binding var code: String
    let label: Copy
    @FocusState private var focused: Bool
    var body: some View {
        ZStack {
            HStack(spacing: 10) {
                ForEach(0..<AuthRules.codeDigits, id: \.self) { index in
                    let digits = Array(code)
                    Text(verbatim: index < digits.count ? String(digits[index]) : "")
                        .font(ComponentStyle.rounded(37.754, .heavy)).frame(width: 47, height: 54.833)
                        .background(.black.opacity(0.04), in: .rect(cornerRadius: 11.686))
                }
            }.accessibilityHidden(true)
            TextField("", text: $code).keyboardType(.numberPad).textContentType(.oneTimeCode).focused($focused)
                .foregroundStyle(.clear).tint(.clear).opacity(0.025).accessibilityLabel(label.text)
        }.contentShape(.rect).onTapGesture { focused = true }
    }
}
struct AccountScreen: View {
    @Bindable var model: AccountPresentation
    @Bindable var settings: SettingsPresentation
    let back: () -> Void
    let withdraw: () -> Void
    var bottomBar: AnyView
    // 設定の NavigationStack の中では、メールアドレスの変更を標準の push で開く（右から入り、指で戻れる）。
    var inNavigation = false
    private var changing: Bool { model.changing || model.pending }
    var body: some View {
        if inNavigation {
            page(change: false)
                .navigationDestination(isPresented: Binding(get: { changing }, set: { if !$0, changing { model.cancel() } })) {
                    page(change: true).toolbar(.hidden, for: .navigationBar)
                }
        } else {
            page(change: changing).onDisappear { model.cancel() }
        }
    }
    private func page(change: Bool) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                Color(white: 246/255)
                    // 入力欄の外を押したら、キーボードを閉じる。
                    .onTapGesture { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
                VStack(spacing: 0) {
                    ZStack(alignment: .topLeading) {
                        if change { changeForm }
                        else { account }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                        .animation(.easeInOut(duration: 0.2), value: change)
                    bottomBar
                }
                if !change { SettingsTitle(copy: Copy("txt.settings.account")) }
                // 知らせは戻るボタンと見出しのすぐ下の真ん中に出す。
                if !change, let message = settings.message { Toast(copy: message, light: true).padding(.top, ComponentStyle.screenTop + 56).padding(.horizontal, 16) }
                HStack {
                    SafetyBack(cancel: model.changing || model.pending) { if model.changing || model.pending { model.cancel() } else { back() } }
                        .modifier(OptionalIdentifier(identifier: model.changing || model.pending ? "account.change.act.cancel" : "account.act.back"))
                    Spacer()
                }.padding(.horizontal, 23).padding(.top, ComponentStyle.screenTop)
                if settings.confirmingLogout {
                    ConfirmDialog(title: Copy("txt.settings.logout_confirm"), detail: nil, yes: Copy("txt.common.logout"), no: Copy("txt.common.cancel"), destructive: true,
                        onConfirm: { Task { await settings.confirmLogout() } }, onCancel: settings.cancelLogout).frame(maxHeight: .infinity)
                }
            }.frame(width: geo.size.width, height: geo.size.height)
        }.ignoresSafeArea().preferredColorScheme(.light).accessibilityIdentifier("account").task { if !change { await model.refresh() } }
    }
    private var account: some View {
        VStack(spacing: 0) {
            // 見出しは SettingsTitle（上に重ねる）。ここはその高さだけ空ける。
            Color.clear.frame(height: 48).padding(.top, ComponentStyle.screenTop)
            HStack(spacing: 10) {
                Text(verbatim: "@").font(ComponentStyle.rounded(22, .semibold)).foregroundStyle(Color(white: 168/255)).accessibilityHidden(true)
                Text(verbatim: model.email).font(ComponentStyle.rounded(17, .semibold)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).accessibilityIdentifier("account.email")
            }.padding(.horizontal, 14).frame(height: 53).background(.white, in: .capsule).padding(.top, 58)
            accountRow(Copy("txt.account.change_email"), asset: "settings-account", action: model.begin).padding(.top, 14).accessibilityIdentifier("account.act.change_email")
            accountRow(Copy("txt.common.logout"), asset: "settings-logout") { settings.confirmingLogout = true }.padding(.top, 17).accessibilityIdentifier("account.act.logout")
            LoadContent(state: model.user, retry: { Task { await model.refresh() } }) { _ in EmptyView() }
            Spacer(minLength: 24)
            SafetyButton(copy: Copy("txt.account.delete"), tint: .red, action: withdraw).accessibilityIdentifier("account.act.delete").padding(.bottom, 135)
        }.padding(.horizontal, 25)
    }
    private func accountRow(_ copy: Copy, asset: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Group {
                    if asset == "settings-account" {
                        Text(verbatim: "@").font(ComponentStyle.rounded(23.2, .bold)).foregroundStyle(.white.opacity(0.8)).frame(width: 29, height: 29)
                            .background(LinearGradient(colors: [Color(red: 0, green: 165/255, blue: 1), Color(red: 166/255, green: 223/255, blue: 1)], startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: 7.519))
                    } else { Image(asset).resizable().frame(width: 29, height: 29) }
                }
                CopyText(copy).font(ComponentStyle.rounded(17, .semibold)); Spacer()
                Image("settings-arrow").resizable().frame(width: 24, height: 24)
            }.padding(.leading, 17).padding(.trailing, 12).frame(height: 53).background(.white).contentShape(.capsule).clipShape(.capsule)
        }.buttonStyle(SettingsRowStyle()).foregroundStyle(.black).accessibilityLabel(copy.text)
    }
    private var changeForm: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if model.result == "done" {
                    Image("account-done").resizable().frame(width: 57, height: 57).frame(maxWidth: .infinity).padding(.top, 420)
                    CopyText(Copy("txt.account.changed")).font(ComponentStyle.rounded(14, .semibold)).foregroundStyle(.gray).frame(maxWidth: .infinity).padding(.top, 33).accessibilityIdentifier("account.change.st.done")
                } else {
                    CopyText(Copy("txt.account.change_email")).font(ComponentStyle.rounded(25, .semibold)).frame(height: 34).padding(.top, 186)
                    Group {
                        if model.pending || model.step == .email {
                            HStack(spacing: 10) {
                                Text(verbatim: "@").font(ComponentStyle.rounded(22, .semibold)).foregroundStyle(Color(white: 168/255)).accessibilityHidden(true)
                                TextField("", text: $model.newEmail, prompt: Text(Copy("txt.account.new_email_label").text).foregroundStyle(Color(white: 200/255))).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                                    .font(ComponentStyle.rounded(17, .semibold))
                                    .accessibilityLabel(Copy("txt.account.new_email_label").text).accessibilityIdentifier("account.change.act.new_email").disabled(model.pending)
                            }.padding(.horizontal, 14).frame(height: 53).background(.white, in: .capsule).padding(.top, 29)
                            if model.pending { CopyText(Copy("txt.account.change_pending")).font(ComponentStyle.rounded(14, .semibold)).foregroundStyle(.gray).multilineTextAlignment(.center).padding(.top, 48).accessibilityIdentifier("account.change.st.pending") }
                            SafetyButton(copy: Copy("txt.common.next")) { if model.pending { model.resume() } else { Task { await model.submit() } } }.disabled(!model.pending && !model.canSubmit).frame(maxWidth: .infinity).padding(.top, model.pending ? 210 : 292).modifier(KeyboardLift()).accessibilityIdentifier("account.change.act.submit")
                        } else {
                            CopyText(Copy("txt.account.codes_sent")).font(ComponentStyle.rounded(15, .semibold)).foregroundStyle(.gray).fixedSize(horizontal: false, vertical: true).padding(.top, 24).accessibilityIdentifier("account.change.st.sent")
                            CopyText(Copy(model.step == .currentCode ? "txt.account.code_current_label" : "txt.account.code_new_label")).font(ComponentStyle.rounded(15, .semibold)).frame(height: 21).padding(.top, 24)
                            CodeBoxes(code: Binding(get: { model.code }, set: { model.code = String($0.filter { $0.isASCII && $0.isNumber }.prefix(AuthRules.codeDigits)) }), label: Copy(model.step == .currentCode ? "txt.account.code_current_label" : "txt.account.code_new_label"))
                                .padding(.top, 11).modifier(OptionalIdentifier(identifier: model.step == .currentCode ? "account.change.act.code_current" : "account.change.act.code_new"))
                            Group {
                                if model.step == .newCode { CopyText(Copy("txt.account.one_left")).accessibilityIdentifier("account.change.st.one_left") }
                                else { Text(verbatim: "") }
                            }.font(ComponentStyle.rounded(14, .semibold)).foregroundStyle(.gray).frame(maxWidth: .infinity).frame(height: 19).padding(.top, 23)
                            SafetyButton(copy: Copy("txt.common.next")) { Task { await model.submit() } }.disabled(!model.canSubmit).frame(maxWidth: .infinity).padding(.top, 31).modifier(KeyboardLift()).accessibilityIdentifier("account.change.act.submit")
                        }
                    }.id(model.step).transition(.asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading)))
                    if let message = model.message { CopyText(message).font(ComponentStyle.rounded(14, .semibold)).foregroundStyle(.gray).frame(maxWidth: .infinity).padding(.top, 31).accessibilityIdentifier("account.change.st.failed") }
                }
            }.padding(.horizontal, 25).padding(.bottom, 20).disabled(model.busy)
                .contentShape(.rect).onTapGesture { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
        }.scrollDismissesKeyboard(.interactively).animation(.easeInOut(duration: 0.2), value: model.step)
    }
}

// キーボードが出たら、ボタンがキーボードの上に見えるところまで、キーボードと同じ動きで上げる（オーナーの指示 2026-12-08）。
// 下の端は、キーボードが出ていない（上げていない）ときにだけ測る。上げた後の位置を測ると、上げる量が揺れ続けて画面が固まる。
struct KeyboardLift: ViewModifier {
    var gap: CGFloat = 20
    @State private var restingBottom: CGFloat = 0
    func body(content: Content) -> some View {
        // 予測の帯もキーボードに含めて、その上に出す（見た目の上端ではなく、知らせてくる枠の上端を使う）。
        let keyboard = KeyboardInset.shared.height
        let limit = UIScreen.main.bounds.height - keyboard - gap
        content
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { value in
                if KeyboardInset.shared.height == 0 { restingBottom = value }
            }
            .offset(y: keyboard > 0 ? -max(0, restingBottom - limit) : 0)
    }
}
