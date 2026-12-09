import SwiftUI
import MapKit
import UIKit

extension PinPresentation {
    func photo(_ person: JSONValue) -> Image {
        person.storageImage().flatMap { images[$0] }.map { Image(uiImage: $0) } ?? Image(uiImage: UIImage())
    }
    func chip(_ person: JSONValue, mine: Bool = false, nameOnly: Bool = false, light: Bool = false) -> some View {
        PersonChip(photo: photo(person), name: person["name"].string ?? "", withdrawn: person["withdrawn"].bool, isSelf: mine, nameOnly: nameOnly, nameColor: light ? .gray : ComponentStyle.meta, onSelect: {}, person: person)
    }
}

struct HomeScreen: View {
    @Bindable var model: PinPresentation
    var ghost: GhostAppearance = .public
    var selectGhost: (Bool) -> Void = { _ in }
    var create: () -> Void
    var open: (PinRecord) -> Void
    var invite: () -> Void = {}
    // チケットを押すと、その場で縦に引き伸ばされながら薄くなり、招待の QR のページになる（オーナーの指示 2026-12-08）。
    // 入れ物がチケットの位置から動きを描けるよう、画面の上の位置を知らせる。
    var ticketFrame: (CGRect) -> Void = { _ in }
    var bottomBar: AnyView
    private func headerBottom(_ geometry: GeometryProxy) -> CGFloat { TabHeaderStyle.top(safeTop: geometry.safeAreaInsets.top) + TabHeaderStyle.height }
    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        if case .loading = model.homeLoad { ProgressView().frame(maxWidth: .infinity) }
                        // 画面に入るたびに、設定・通知と同じく、まとまりを順に下から浮かび上がらせる（オーナーの指示 2026-12-08）。
                        ForEach(Array(HomeSection.allCases.enumerated()), id: \.element) { order, section in
                            let rows = model.rows(section)
                            if rows.isEmpty {
                                Color.clear.frame(height: 0).accessibilityIdentifier(section.emptyIdentifier)
                            } else {
                                VStack(alignment: .leading, spacing: 8) {
                                    CurvedBubble {
                                        HStack(spacing: 10) {
                                            Image(section == .plain ? "home-section-plain" : "home-section").resizable().scaledToFit().frame(width: 21, height: 21)
                                            CopyText(section.copy).font(ComponentStyle.rounded(15.6, .medium))
                                        }.foregroundStyle(section == .plain ? Color.gray : Color.green)
                                    }.fixedSize().accessibilityIdentifier(section.identifier)
                                    ForEach(rows) { pin in HomePinRow(model: model, pin: pin, open: { open(pin) }) }
                                }.riseIn(order)
                            }
                        }
                        if model.pins.isEmpty, model.homeLoad.stateKey != "st.loading", model.homeLoad.stateKey != "st.error" {
                            CopyText(Copy("txt.home.empty")).frame(maxWidth: .infinity).accessibilityIdentifier("home.st.empty")
                        }
                    }.padding(.horizontal, 20).padding(.top, 43 + headerBottom(geometry)).padding(.bottom, 16)
                }.refreshable { await model.refreshHome() }.accessibilityIdentifier("home.act.refresh")
                // 上の端：見出しの後ろをぼかして一覧を下へ潜らせる。ぼかしはロゴのすぐ下から始まる（オーナーの指示 2026-12-08）。
                .overlay(alignment: .top) {
                    ZStack(alignment: .top) {
                        TopBlurBand(solid: headerBottom(geometry) - TabHeaderStyle.height / 2)
                    // 見出しは地図と同じ置き方（TabHeaderStyle）。＋は地図の＋と同じ 45 の丸。
                    HStack(spacing: TabHeaderStyle.spacing) {
                        DenshinLogo().accessibilityIdentifier("home.logo")
                        GhostToggle(state: ghost, currentGhost: ghost == .ghost, onSelect: selectGhost, light: true).accessibilityIdentifier("home.ghost_toggle")
                        Spacer(minLength: 0)
                        Button(action: create) { Image(systemName: "plus").font(.system(size: 21, weight: .medium)).frame(width: 45, height: 45) }
                            .buttonStyle(.plain).glassSurface(.regular.interactive().asButton(), in: .circle)
                            .accessibilityLabel(Copy("txt.pin.create_title").text).accessibilityIdentifier("home.act.create_pin")
                    }.tabHeaderPlacement(safeTop: geometry.safeAreaInsets.top)
                    }
                }
                if let remaining = model.remaining {
                    Button(action: invite) {
                        InviteTicket(remaining: remaining)
                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { ticketFrame($0) }
                    }.buttonStyle(PressFeedback(scale: 1.06)).accessibilityIdentifier("home.invite_banner.act.open").padding(.horizontal, 16).padding(.bottom, 15)
                }
                bottomBar
            }.background(alignment: .bottomTrailing) { Image("home-cloud").resizable().scaledToFit().frame(width: 300).offset(x: 65, y: -190) }
                .background(Color(white: 242/255)).overlay(alignment: .top) {
                    if let notice = model.homeNotice {
                        Toast(copy: notice, retry: { Task { await model.refreshHome() } }, light: true).padding(.top, 105).padding(.horizontal, 16)
                            .modifier(OptionalIdentifier(identifier: model.homeLoad.stateKey == "st.error" ? "home.st.error" : nil))
                    }
                }.accessibilityElement(children: .contain).accessibilityIdentifier(model.homeLoad.stateKey).accessibilityIdentifier("home")
                // 読み込み中・空・一覧の切り替えは、200ms のクロスフェード。
                .animation(.easeInOut(duration: 0.2), value: model.homeLoad.stateKey)
                .animation(.easeInOut(duration: 0.2), value: model.pins.isEmpty)
        }.ignoresSafeArea().preferredColorScheme(.light)
    }
}
// Home の招待のチケット。押したときの動き（入れ物が重ねて描く）でも同じものを使う。
struct InviteTicket: View {
    static let color = Color(red: 1, green: 94/255, blue: 117/255)
    let remaining: Int
    var identified = true
    // 招待の画面から戻るときは、枠に合わせて縦に伸ばす（角の丸みは伸ばさない）。
    var height: CGFloat = 73
    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 12) {
                Image("home-invite").resizable().frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 3) {
                    CopyText(Copy("txt.home.invite_banner")).font(ComponentStyle.rounded(13.7, .semibold)).modifier(OptionalIdentifier(identifier: identified ? "home.invite_banner" : nil))
                    CopyText(Copy("txt.home.invite_remaining", String(remaining))).font(ComponentStyle.rounded(11.7)).padding(.horizontal, 9).padding(.vertical, 5)
                        .background(Color(red: 241/255, green: 52/255, blue: 80/255), in: .capsule).modifier(OptionalIdentifier(identifier: identified ? "home.invite_banner.remaining" : nil))
                }
                Spacer(minLength: 0)
            }.padding(9).frame(maxHeight: .infinity).background(Self.color)
            Image("home-ticket").resizable().frame(width: 2, height: height)
            Self.color.opacity(0.65).frame(width: 70)
        }.frame(height: height).clipShape(.rect(cornerRadius: 16)).foregroundStyle(.white)
    }
}
struct HomePinRow: View {
    let model: PinPresentation
    let pin: PinRecord
    let open: () -> Void
    @Environment(\.safety) private var safety
    // 長押しで人の sheet を開いたとき、指を離したときの行の「押した」を PIN を開くのに使わない。
    @State private var heldAt: Date?
    private func tap() {
        if let heldAt, Date().timeIntervalSince(heldAt) < 3 { self.heldAt = nil; return }
        open()
    }
    private func hold() {
        guard !pin.mine, safety != nil else { return }
        heldAt = Date(); safety?.openPerson(pin.host)
    }
    var body: some View {
        // 行ぜんたいを1つのボタンにして、押した感触（少し大きく・少し薄く）を行ぜんたいに出す（オーナーの指示 2026-12-08）。
        // 押すと PIN、長押しするとホストのプロフィール（ブロック・通報）を開く（オーナーの指示 2026-12-09）。
        Button(action: tap) {
        HStack(alignment: .center, spacing: 12) {
            model.photo(pin.host).resizable().scaledToFill().frame(width: 58, height: 58).clipShape(.rect(cornerRadius: 13))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    // 行の人物も共通 PersonChip の自己判定と読み上げを使用する。
                    PersonChip(photo: model.photo(pin.host), name: pin.host["name"].string ?? "", withdrawn: pin.host["withdrawn"].bool, isSelf: pin.mine, nameOnly: true, nameColor: .black.opacity(0.34), nameFont: ComponentStyle.rounded(14.979, .medium), onSelect: {}, person: pin.host, tapThrough: true).accessibilityIdentifier("home.pins.row.host")
                    if pin.recruiting { Text(verbatim: pin.counts).font(ComponentStyle.rounded(14.979, .medium)).foregroundStyle(.black.opacity(0.34)).accessibilityIdentifier("home.pins.row.counts") }
                }
                Text(verbatim: pin.body).font(ComponentStyle.rounded(17.2, .medium)).foregroundStyle(.black).frame(maxWidth: .infinity, alignment: .leading).lineLimit(2).accessibilityIdentifier("home.pins.row.body")
                HStack(spacing: 4) { Image("home-locate").resizable().frame(width: 9, height: 9); CopyText(Copy("txt.home.locate")) }
                    .font(ComponentStyle.rounded(9.678, .medium)).foregroundStyle(.black.opacity(0.28))
                    .accessibilityIdentifier("home.pins.row.act.locate")
                if pin.section == .joined { CopyText(Copy(pin.state == "planned" ? "txt.pin.state_planned" : "txt.pin.state_arrived")).font(ComponentStyle.rounded(11)).foregroundStyle(.green).accessibilityIdentifier("home.pins.row.my_state") }
            }
        }.overlay(alignment: .trailing) { if pin.recruiting { AvatarStack(photos: pin.arrived.map(model.photo), total: pin.arrivedCount, light: true, surfaceColor: Color(white: 242/255)).accessibilityIdentifier("home.pins.row.arrived").allowsHitTesting(false) } }
            .contentShape(.rect)
        }.buttonStyle(PressFeedback(scale: 1.06))
            .simultaneousGesture(LongPressGesture(minimumDuration: 0.5).onEnded { _ in hold() })
            .sensoryFeedback(.impact(weight: .medium), trigger: heldAt) { _, new in new != nil }
            .accessibilityAction(named: Text(verbatim: "@" + (pin.host["name"].string ?? ""))) { hold() }
            .accessibilityIdentifier("home.pins.row.act.open").padding(.bottom, 7)
    }
}

struct PinOverlay: View {
    @Environment(\.mapToast) private var mapToast
    @Bindable var model: PinPresentation
    var currentLocation: GeoCoordinate?
    @State private var counterReturnLevel: PinSheetLevel?
    @State private var bodyHeight: CGFloat = 50
    // 本文の入力中の sheet の高さ。キーボードが本文の欄に届かなければ sheet は動かさず、届く分だけ上げる。
    // 入力を始めたときの sheet の上端と欄の下端を覚え、キーボードと同じ動き（同じ更新）で高さを決める。
    @State private var sheetTop: CGFloat = 0
    @State private var fieldBottom: CGFloat = 0
    @State private var typingStart: (top: CGFloat, field: CGFloat)?
    private var keyboard: KeyboardInset { KeyboardInset.shared }
    static let keyboardGap: CGFloat = 14
    // キーボードの上に浮く sheet は、指定した高さより約 23 高く見える（シミュレータの画像で測った）。
    static let floatingExtra: CGFloat = 23
    private var typingHeight: CGFloat? {
        guard model.editingBody, let typingStart, keyboard.height > 0 else { return nil }
        let keyboardTop = UIScreen.main.bounds.height - keyboard.height
        let lift = max(0, typingStart.field + Self.keyboardGap - keyboardTop)
        // iOS 18〜25 の sheet は、指定した高さのまま見える（26 のように約 23 高くは見えない。iPhone SE・iOS 18 のシミュレータで見た）。
        if #unavailable(iOS 26.0) { return max(120, keyboardTop - (typingStart.top - lift)) }
        return max(120, keyboardTop - (typingStart.top - lift) - Self.floatingExtra)
    }
    private var detent: PresentationDetent {
        if let typingHeight { return .height(typingHeight) }
        switch model.sheetLevel {
        case .half: return .fraction(0.5)
        case .threeQuarter: return .fraction(0.75)
        case .full: return .large
        }
    }
    private var sheetPresented: Binding<Bool> {
        Binding(get: { model.surface == .detail || model.surface == .edit }, set: { shown in
            if !shown, model.surface == .detail || model.surface == .edit { model.close() }
        })
    }
    var body: some View {
        GeometryReader { geometry in
            Color.clear.allowsHitTesting(false)
            .sheet(isPresented: sheetPresented) {
                StandardSheet(close: model.surface == .edit ? model.closeEditor : model.close, beforeClose: model.surface == .detail ? AnyView(PinMore(model: model)) : nil, identifier: model.surface == .edit ? "pin_edit.act.close" : "pin.act.close", disabled: model.working) {
                    ZStack(alignment: .top) {
                        if model.surface == .edit { PinEditor(model: model, currentLocation: currentLocation, bodyHeightChanged: { bodyHeight = $0 }, fieldBottomChanged: { if typingStart == nil { fieldBottom = $0 } }).transition(.opacity) }
                        else { PinDetail(model: model).transition(.opacity) }
                        if model.deleteVisible || model.blockTarget != nil {
                            ConfirmDialog(title: Copy(model.deleteVisible ? (model.draft.original?.recruiting == true ? "txt.pin.delete_confirm" : "txt.pin.delete_confirm_plain") : "txt.block.confirm"), detail: nil,
                                yes: Copy(model.deleteVisible ? "txt.pin.delete" : "txt.block.block"), destructive: true,
                                onConfirm: { Task { if model.deleteVisible { await model.confirmDelete() } else { await model.confirmBlock() } } },
                                onCancel: { if model.deleteVisible { model.cancelDelete() } else { model.cancelBlock() } })
                        }
                    }
                }
                .animation(PinSheetMotion.sheet, value: model.surface)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { if typingStart == nil { sheetTop = $0 } }
                .onChange(of: model.editingBody) { _, editing in typingStart = editing ? (sheetTop, fieldBottom) : nil }
                .presentationDetents(typingHeight.map { [.height($0)] } ?? [.fraction(0.5), .fraction(0.75), .large], selection: Binding(get: { detent }, set: {
                    guard typingHeight == nil else { return }
                    model.sheetLevel = $0 == .large ? .full : $0 == .fraction(0.75) ? .threeQuarter : .half
                }))
                // 画面が切り替わるとき、高さの候補の入れ替えで sheet が大きくなることがある。決めた高さを置き直す。
                .onChange(of: model.surface) { _, _ in
                    let level = model.sheetLevel
                    Task { @MainActor in
                        await Task.yield()
                        if model.sheetLevel != level { withAnimation(PinSheetMotion.sheet) { model.sheetLevel = level } }
                    }
                }
                .onChange(of: model.counter) { old, new in
                    withAnimation(PinSheetMotion.sheet) {
                        if old == nil, new != nil, model.sheetLevel == .half {
                            counterReturnLevel = .half; model.sheetLevel = .threeQuarter
                        } else if new == nil, let level = counterReturnLevel {
                            if model.sheetLevel == .threeQuarter { model.sheetLevel = level }
                            counterReturnLevel = nil
                        }
                    }
                }
                .presentationDragIndicator(.visible)
                .nonDimmingSheet()
                // 入力中に sheet の外（地図）を押したら、sheet は閉じずにキーボードだけ閉じる。
                .interactiveDismissDisabled(model.working || model.editingBody)
                .preferredColorScheme(.dark)
                .fullScreenCover(isPresented: $model.joined) { PinJoined(model: model).preferredColorScheme(.dark) }
            }
        }.preferredColorScheme(.dark)
            .onChange(of: model.mapNotice, initial: true) { _, notice in mapToast(notice) }
            .onDisappear { mapToast(nil) }
    }
}
// PIN の sheet の見出し（詳細・参加・作成編集で共通）。位置と大きさは Figma と同じ（オーナーの指示 2026-12-08「完全一致」）。17pt Semibold、白 29%。
struct PinSheetTitle: View {
    let text: String
    static func textWidth(_ text: String) -> CGFloat {
        let font = UIFont.systemFont(ofSize: 17, weight: .semibold)
        let rounded = font.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: 17) } ?? font
        return ceil((text as NSString).size(withAttributes: [.font: rounded]).width)
    }
    var body: some View {
        // Figma「仮 / 見出し」の数どおり：高さ42の中で、ロゴの枠 62×21 は上10、文字は左72・上14・行の高さ24。
        // ロゴの絵は枠から上下左右に約4.43はみ出す（Figma の inset -21.66% / -7.14%）。
        ZStack(alignment: .topLeading) {
            PinBrandLogo().frame(width: 62 + 4.43 * 2, height: 21 + 4.43 * 2).offset(x: -4.43, y: 10 - 4.43)
            Text(verbatim: text).font(ComponentStyle.rounded(17, .semibold)).foregroundStyle(.white.opacity(0.29))
                .lineLimit(1).frame(height: 24).fixedSize().offset(x: 72, y: 14)
        }.frame(width: 72 + Self.textWidth(text), height: 42, alignment: .topLeading)
            .padding(.leading, 5)  // 左に5空ける（オーナーの指示 2026-12-08）
    }
}
struct PinClose: View {
    let identifier: String
    let action: () -> Void
    var body: some View {
        CloseButton(action: action)
            .accessibilityLabel(Copy("txt.common.close").text).accessibilityIdentifier(identifier)
    }
}
struct PinDetail: View {
    @Bindable var model: PinPresentation
    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                if let notice = model.notice {
                    VStack(spacing: 0) {
                        Button { if model.errorWord == "not_found" { model.close() } else { Task { await model.refreshDetail() } } } label: {
                            Image(systemName: model.errorWord == "not_found" ? "xmark" : "arrow.trianglehead.clockwise")
                                .font(.system(size: 64, weight: .regular))
                                .foregroundStyle(ComponentStyle.meta)
                        }.buttonStyle(.plain).accessibilityLabel(Copy(model.errorWord == "not_found" ? "txt.common.close" : "txt.common.retry").text)
                            .padding(.top, 70)
                        CopyText(notice).font(ComponentStyle.rounded(12))
                            .foregroundStyle(.white.opacity(0.61)).multilineTextAlignment(.center)
                            .padding(.top, 80)
                    }.frame(maxWidth: .infinity)
                        .modifier(OptionalIdentifier(identifier: model.errorWord == "not_found" ? "pin.st.gone" : "pin.st.error"))
                } else if case .loading = model.detailLoad {
                    ProgressView().frame(maxWidth: .infinity)
                } else if let pin = model.selected {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(spacing: 18) {
                            model.photo(pin.host).resizable().scaledToFill().frame(width: 62, height: 62).clipShape(.rect(cornerRadius: 11))
                            if pin.recruiting { PinBadge().accessibilityIdentifier("pin.recruiting_badge") }
                            Spacer()
                        }
                        HStack(alignment: .center, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: pin.body).font(ComponentStyle.rounded(20, .semibold)).accessibilityIdentifier("pin.body")
                        HStack(spacing: 8) {
                            model.chip(pin.host, mine: pin.mine, nameOnly: true).accessibilityIdentifier("pin.host")
                            Text(verbatim: pin.counts).accessibilityIdentifier("pin.counts")
                            CopyText(Copy("txt.pin.remaining_format", PinText.remaining(pin.expires.timeIntervalSince(model.now)))).font(ComponentStyle.rounded(11)).accessibilityIdentifier("pin.expires")
                            Spacer(minLength: 0)
                        }.font(ComponentStyle.rounded(12)).foregroundStyle(ComponentStyle.meta)
                            .frame(height: 22)
                        }
                            Spacer(minLength: 8)
                            AvatarStack(photos: pin.arrived.map(model.photo), total: pin.arrivedCount)
                        }
                        if pin.mine {
                            Toggle(isOn: Binding(get: { pin.recruiting }, set: { value in Task { await model.setRecruiting(value) } })) {
                                Label { CopyText(Copy("txt.pin.recruit_label")).foregroundStyle(.white.opacity(0.29)) } icon: { Image("pin-recruit-switch").resizable().frame(width: 20, height: 20) }
                            }.font(ComponentStyle.rounded(14, .semibold))
                                .padding(.leading, 16).padding(.trailing, 12).frame(height: 49)
                                .background(.white.opacity(0.13), in: .capsule)
                                .disabled(model.working).tint(.green).accessibilityIdentifier("pin.act.recruit_switch")
                        }
                        VStack(alignment: .leading, spacing: 12) {
                            CopyText(Copy("txt.pin.arrived_heading")).font(ComponentStyle.rounded(13, .semibold)).accessibilityIdentifier("pin.arrived.heading")
                            // 名簿は中身の高さのまま並べ、sheet ごとスクロールして読む（オーナーの指示 2026-12-08）。
                            VStack(alignment: .leading, spacing: 12) {
                                HStack { model.chip(pin.host, mine: pin.mine).accessibilityIdentifier("pin.arrived.first"); CopyText(Copy("txt.pin.host_mark")) }
                                ForEach(Array(pin.arrived.enumerated()), id: \.offset) { _, person in model.chip(person) }
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }.accessibilityElement(children: .contain).accessibilityIdentifier("pin.arrived_list")
                        if !pin.planned.isEmpty {
                            VStack(alignment: .leading, spacing: 12) {
                                CopyText(Copy("txt.pin.planned_heading")).font(ComponentStyle.rounded(13, .semibold)).accessibilityIdentifier("pin.planned.heading")
                                VStack(alignment: .leading, spacing: 12) {
                                    ForEach(Array(pin.planned.enumerated()), id: \.offset) { index, person in
                                        model.chip(person).modifier(OptionalIdentifier(identifier: index == 0 ? "pin.planned.first" : nil))
                                    }
                                }.frame(maxWidth: .infinity, alignment: .leading)
                            }.accessibilityElement(children: .contain).accessibilityIdentifier("pin.planned_list")
                        }
                    }.padding(.top, 18).padding(.bottom, 96)
                }
            }.padding(.horizontal, 22)
                // 操作のボタンは浮かせる。行をまるごと空けず、内容はボタンの下まで使う。
                .overlay(alignment: .bottomTrailing) {
                    if model.notice == nil {
                        SheetCornerActions {
                            PinMainButton(model: model).accessibilityIdentifier("pin.act.main")
                        }
                    }
                }
        }.accessibilityElement(children: .contain).modifier(OptionalIdentifier(identifier: model.expanded ? "pin.st.expanded" : nil))
            .accessibilityIdentifier("pin.act.expand").accessibilityIdentifier(model.detailLoad.stateKey).accessibilityIdentifier("pin")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    PinSheetTitle(text: String(Copy("txt.home.section_plain").text.dropFirst(2)))
                }.hiddenSharedBackground()

            }
    }
}
struct PinMore: View {
    @Environment(\.safety) private var safety
    @Bindable var model: PinPresentation
    var body: some View {
        Menu {
            if model.canCancelAttendance {
                Button { Task { await model.attend("cancel") } } label: { CopyText(Copy("txt.pin.cancel")) }.accessibilityIdentifier("pin.act.cancel")
            }
            if model.selected?.mine == false {
                Button { if let pin = model.selected { safety?.openReport(.pin(pin)) } } label: { CopyText(Copy("txt.report.report")) }
                Button(action: model.requestBlock) { CopyText(Copy("txt.block.block")) }
            }
        } label: { Image(systemName: "ellipsis") }
            .disabled(model.selected?.mine != false || model.notice != nil)
            .accessibilityIdentifier("pin.act.more")
    }
}

struct PinMainButton: View {
    @Bindable var model: PinPresentation
    var body: some View {
        Group {
            if model.main == .working { HStack { ProgressView(); CopyText(model.main.copy) }.font(ComponentStyle.rounded(16, .semibold)).frame(width: 164, height: 48).glassSurface(.regular, in: .capsule) }
            else if model.main == .none || model.errorWord == "not_found" { Color.clear.frame(width: 0, height: 0) }
            else {
                Button { Task { if model.main == .edit { await model.beginEdit() } else { await model.attend(model.main.rawValue) } } } label: {
                    if model.main == .edit { Image("pin-edit-icon").resizable().scaledToFit().frame(width: 23, height: 23).frame(width: 49, height: 48) }
                    else { HStack { if model.main == .arrive { Image("pin-check").resizable().frame(width: 18, height: 14) }; CopyText(model.main.copy) }.font(ComponentStyle.rounded(16, .semibold)).padding(.horizontal, 22).frame(height: 48) }
                }.buttonStyle(.plain).modifier(SheetActionGlass(tint: model.main == .arrive ? .green : model.main == .leave ? .red : .clear)).disabled(model.main == .full)
                    .accessibilityLabel(model.main.copy.text)
            }
        }.accessibilityIdentifier(model.main.identifier)
    }
}
struct PinBadge: View {
    var body: some View {
        CurvedBubble {
            HStack(spacing: 10) { Image("pin-badge").resizable().frame(width: 21, height: 21); CopyText(Copy("txt.pin.recruiting")) }
                .font(ComponentStyle.rounded(16, .semibold)).foregroundStyle(Color(red: 52/255, green: 199/255, blue: 89/255))
        }.fixedSize()
    }
}
struct PinJoined: View {
    @Bindable var model: PinPresentation
    var body: some View {
        NavigationStack {
        VStack(spacing: 0) {
            if let pin = model.selected {
                model.photo(pin.host).resizable().scaledToFill().frame(width: 94, height: 94).clipShape(.rect(cornerRadius: 18))
                    .overlay(alignment: .topLeading) { PinBadge().offset(x: 53, y: -17) }.padding(.top, 97).accessibilityIdentifier("pin_joined.host_avatar")
            }
            Spacer().frame(height: model.joinedUnknown ? 72 : 118)
            if !model.joinedUnknown {
                Image("pin-joined-check").resizable().scaledToFit().frame(width: 58, height: 58).accessibilityIdentifier("pin_joined.check")
                CopyText(Copy("txt.pin.joined_title")).font(ComponentStyle.rounded(20, .semibold)).foregroundStyle(.white.opacity(0.61)).padding(.top, 25).accessibilityIdentifier("pin_joined.title")
            }
            CopyText(Copy(model.joinedUnknown ? "txt.pin.joined_unknown" : "txt.pin.joined_message")).font(ComponentStyle.rounded(13, .semibold)).multilineTextAlignment(.center).foregroundStyle(.white.opacity(0.48)).lineSpacing(8).padding(.top, 30)
                .modifier(OptionalIdentifier(identifier: model.joinedUnknown ? "pin_joined.st.unknown" : nil)).accessibilityIdentifier("pin_joined.message")
            Spacer()
        }.padding(.horizontal, 30).foregroundStyle(.white.opacity(0.6)).frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityIdentifier("pin_joined")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    PinSheetTitle(text: String(Copy("txt.home.section_plain").text.dropFirst(2)))
                }.hiddenSharedBackground()
                ToolbarItem(placement: .topBarTrailing) { PinClose(identifier: "pin_joined.act.close") { model.joined = false } }
            }
        }.presentationBackground(.ultraThinMaterial)
    }
}

// sheet外の地図を押した場合も閉じる。既存のボタン・地図の操作はキャンセルしない。
private struct PinCounterOutsideTap: UIViewRepresentable {
    let enabled: Bool
    let excluded: [CGRect]
    let dismiss: () -> Void
    func makeUIView(context: Context) -> Observer {
        let view = Observer(); view.isUserInteractionEnabled = false; return view
    }
    func updateUIView(_ view: Observer, context: Context) {
        view.excluded = excluded; view.dismiss = dismiss; view.tap.isEnabled = enabled
    }
    static func dismantleUIView(_ view: Observer, coordinator: ()) { view.detach() }
    final class Observer: UIView, UIGestureRecognizerDelegate {
        var excluded: [CGRect] = []
        var dismiss: () -> Void = {}
        private weak var observedWindow: UIWindow?
        lazy var tap: UITapGestureRecognizer = {
            let recognizer = UITapGestureRecognizer(target: self, action: #selector(outsideTapped))
            recognizer.cancelsTouchesInView = false
            recognizer.delaysTouchesBegan = false; recognizer.delaysTouchesEnded = false
            recognizer.delegate = self
            return recognizer
        }()
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard observedWindow !== window else { return }
            detach()
            window?.addGestureRecognizer(tap); observedWindow = window
        }
        func detach() { observedWindow?.removeGestureRecognizer(tap); observedWindow = nil }
        @objc private func outsideTapped() { dismiss() }
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            !excluded.contains { $0.contains(touch.location(in: self)) }
        }
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { true }
    }
}

private struct PinCounterFrames: PreferenceKey {
    static var defaultValue: [String: CGRect] { [:] }
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}
private struct PinCounterBounds: ViewModifier {
    let key: String
    func body(content: Content) -> some View {
        content.background {
            GeometryReader { geometry in
                Color.clear.preference(key: PinCounterFrames.self, value: [key: geometry.frame(in: .named("pin.editor"))])
            }
        }
    }
}

@MainActor enum PinSheetMotion {
    static let sheet = Animation.easeInOut(duration: 0.3)
    static let counter = Animation.easeInOut(duration: 0.2)
    static let counterTransition = AnyTransition.asymmetric(
        insertion: .offset(y: -12).combined(with: .opacity),
        removal: .offset(y: 12).combined(with: .opacity))
}

enum PinNumberPillStyle {
    static let minimumWidth: CGFloat = 64
    static let height: CGFloat = 32
    static let horizontalPadding: CGFloat = 12
}

// yumegaoka の numberPill：内容幅に左右12 pt、最小64×32 pt。
struct PinNumberPill<Value: View>: View {
    @ViewBuilder let value: () -> Value
    var body: some View {
        HStack(spacing: 4) {
            value().foregroundStyle(.white.opacity(0.74))
            Image("pin-number-arrows").rotationEffect(.degrees(-45)).frame(width: 12.021, height: 12.021)
        }.font(ComponentStyle.rounded(20, .semibold)).padding(.horizontal, PinNumberPillStyle.horizontalPadding)
            .frame(minWidth: PinNumberPillStyle.minimumWidth, minHeight: PinNumberPillStyle.height)
            .background(.black.opacity(0.13), in: .capsule).fixedSize()
    }
}

struct PinEditor: View {
    @Bindable var model: PinPresentation
    var currentLocation: GeoCoordinate?
    var bodyHeightChanged: (CGFloat) -> Void = { _ in }
    var fieldBottomChanged: (CGFloat) -> Void = { _ in }
    @FocusState private var bodyFocused: Bool
    @State private var capacityIncreasing = true
    @State private var durationIncreasing = true
    @State private var counterBounds: [String: CGRect] = [:]
    var body: some View {
        ZStack {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 18) {
                    TextField(Copy("txt.pin.body_placeholder").text, text: $model.draft.body, axis: .vertical).font(ComponentStyle.rounded(18.6)).padding(.horizontal, 17).frame(minHeight: 50)
                        .background(.white.opacity(0.13), in: .rect(cornerRadius: 25)).focused($bodyFocused).accessibilityIdentifier("pin_edit.act.body")
                        // 改行は入れない。改行のキーは入力を終える。
                        .onChange(of: model.draft.body) { _, value in
                            if value.contains(where: \.isNewline) { model.draft.body = value.filter { !$0.isNewline }; bodyFocused = false }
                        }
                        .submitLabel(.done)
                        // 本文の欄の外を押したら、キーボードを閉じて sheet を元の高さに戻す。
                        .background(ChatOutsideTap(active: bodyFocused) { bodyFocused = false })
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { fieldBottomChanged($0) }
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                            bodyHeightChanged(height)
#if DEBUG
                            GestureTrace.shared.record(["bodyHeight": Double(height)])
#endif
                        }
                        .simultaneousGesture(TapGesture().onEnded { closeCounter() })
                    Group {
                    VStack(spacing: 0) {
                        toggle("txt.pin.recruit_label", asset: "pin-recruit-switch", value: $model.draft.recruiting).accessibilityIdentifier("pin_edit.act.recruit_switch")
                        if model.draft.recruiting {
                            Divider().padding(.leading, 45).padding(.trailing, 16)
                            toggle("txt.pin.capacity_label", asset: "pin-capacity", value: Binding(get: { model.draft.capacityEnabled }, set: { model.draft.capacityEnabled = $0; if $0 { model.draft.capacity = PinRules.capacityInitial } })).accessibilityIdentifier("pin_edit.act.capacity_switch")
                            if model.draft.capacityEnabled {
                                if model.counter == "capacity" {
                                    HStack(spacing: 15) {
                                        Button { capacityIncreasing = false; withAnimation(PinSheetMotion.counter) { model.stepCapacity(-1) } } label: { Image(systemName: "minus").frame(width: 42, height: 42).background(.white.opacity(0.3), in: .circle) }.accessibilityIdentifier("pin_edit.act.capacity_minus")
                                        Button { withAnimation(PinSheetMotion.counter) { model.counter = nil } } label: { Text(verbatim: String(model.draft.capacity)).contentTransition(.numericText(countsDown: !capacityIncreasing)).accessibilityIdentifier("pin_edit.capacity_value").frame(width: 147, height: 59).background(.black.opacity(0.13), in: .capsule) }.accessibilityIdentifier("pin_edit.act.capacity_expand")
                                        Button { capacityIncreasing = true; withAnimation(PinSheetMotion.counter) { model.stepCapacity(1) } } label: { Image(systemName: "plus").frame(width: 42, height: 42).background(.white.opacity(0.3), in: .circle) }.accessibilityIdentifier("pin_edit.act.capacity_plus")
                                    }.font(ComponentStyle.rounded(30, .semibold)).padding(.vertical, 10).transition(PinSheetMotion.counterTransition).accessibilityElement(children: .contain).accessibilityIdentifier("pin_edit.st.expanded").modifier(PinCounterBounds(key: "capacity"))
                                } else {
                                    HStack {
                                        CopyText(Copy("txt.pin.number_label")).font(ComponentStyle.rounded(16.619, .medium)).foregroundStyle(.white.opacity(0.77))
                                        Spacer(minLength: 8)
                                        Button { withAnimation(PinSheetMotion.counter) { model.counter = "capacity" } } label: {
                                            PinNumberPill { Text(verbatim: String(model.draft.capacity)).accessibilityIdentifier("pin_edit.capacity_value") }
                                        }.accessibilityIdentifier("pin_edit.act.capacity_expand")
                                    }.padding(.leading, 45).padding(.trailing, 12).frame(height: 48).modifier(PinCounterBounds(key: "capacity"))
                                }
                            }
                        }
                        if model.draft.original == nil {
                            Divider().padding(.leading, 45).padding(.trailing, 16)
                            toggle("txt.pin.duration_label", asset: "pin-recruit-switch", value: Binding(get: { model.draft.durationEnabled }, set: { model.draft.durationEnabled = $0; if $0 { model.draft.durationIndex = 0 } })).accessibilityIdentifier("pin_edit.act.duration_switch")
                            if model.draft.durationEnabled {
                                if model.counter == "duration" {
                                    HStack(spacing: 15) {
                                        Button { durationIncreasing = false; withAnimation(PinSheetMotion.counter) { model.stepDuration(-1) } } label: { Image(systemName: "minus").frame(width: 42, height: 42).background(.white.opacity(0.3), in: .circle) }.accessibilityIdentifier("pin_edit.act.duration_minus")
                                        Button { withAnimation(PinSheetMotion.counter) { model.counter = nil } } label: { CopyText(Copy(PinRules.durationKeys[model.draft.durationIndex])).contentTransition(.numericText(countsDown: !durationIncreasing)).accessibilityIdentifier("pin_edit.duration_value").frame(width: 147, height: 59).background(.black.opacity(0.13), in: .capsule) }.accessibilityIdentifier("pin_edit.act.duration_expand")
                                        Button { durationIncreasing = true; withAnimation(PinSheetMotion.counter) { model.stepDuration(1) } } label: { Image(systemName: "plus").frame(width: 42, height: 42).background(.white.opacity(0.3), in: .circle) }.accessibilityIdentifier("pin_edit.act.duration_plus")
                                    }.font(ComponentStyle.rounded(30, .semibold)).padding(.vertical, 10).transition(PinSheetMotion.counterTransition).accessibilityElement(children: .contain).accessibilityIdentifier("pin_edit.st.expanded").modifier(PinCounterBounds(key: "duration"))
                                } else {
                                    HStack {
                                        CopyText(Copy("txt.pin.number_label")).font(ComponentStyle.rounded(16.619, .medium)).foregroundStyle(.white.opacity(0.77))
                                        Spacer(minLength: 8)
                                        Button { withAnimation(PinSheetMotion.counter) { model.counter = "duration" } } label: {
                                            PinNumberPill { CopyText(Copy(PinRules.durationKeys[model.draft.durationIndex])).accessibilityIdentifier("pin_edit.duration_value") }
                                        }.accessibilityIdentifier("pin_edit.act.duration_expand")
                                    }.padding(.leading, 45).padding(.trailing, 12).frame(height: 48).modifier(PinCounterBounds(key: "duration"))
                                }
                            }
                        }
                    }.background(.white.opacity(0.13), in: .rect(cornerRadius: 25))
                    Button { model.beginPlace(current: currentLocation) } label: {
                        HStack(spacing: 12) { Image("pin-place-icon").resizable().scaledToFit().frame(width: 19, height: 22); CopyText(Copy(model.draft.place == nil ? "txt.pin.insert_map" : "txt.pin.change_map")); Spacer() }.padding(.horizontal, 16).frame(height: 50)
                            .contentShape(.rect(cornerRadius: 25))
                    }.background(.white.opacity(0.13), in: .rect(cornerRadius: 25)).disabled(model.area == nil).accessibilityIdentifier("pin_edit.act.place")
                    if model.draft.original != nil {
                        CopyText(Copy("txt.pin.duration_fixed")).font(ComponentStyle.rounded(12)).accessibilityIdentifier("pin_edit.duration_fixed")
                        Button { model.deleteVisible = true } label: { CopyText(Copy("txt.pin.delete")) }.foregroundStyle(.red).accessibilityIdentifier("pin_edit.act.delete")
                    }
                    CopyText(Copy("txt.pin.limits_note", String(PinRules.daily), String(PinRules.active))).font(ComponentStyle.rounded(10)).foregroundStyle(.white.opacity(0.48)).frame(maxWidth: .infinity, alignment: .leading).accessibilityIdentifier("pin_edit.limits_note")
                    }
                }.disabled(model.working).padding(.horizontal, 22).padding(.top, 30).padding(.bottom, 30)
            }.scrollDismissesKeyboard(.interactively)
        }.opacity(model.working ? 0.35 : 1)
        if model.working {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityIdentifier("pin_edit.st.saving")
        }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(.rect).coordinateSpace(name: "pin.editor")
            .onPreferenceChange(PinCounterFrames.self) { counterBounds = $0 }
            .background { PinCounterOutsideTap(enabled: model.counter != nil, excluded: Array(counterBounds.values), dismiss: closeCounter) }
            .onChange(of: bodyFocused) { _, focused in withAnimation(PinSheetMotion.sheet) { model.editingBody = focused } }
            .onDisappear { model.editingBody = false }
            .buttonStyle(.plain).foregroundStyle(.white.opacity(0.77))
            .accessibilityElement(children: .contain).accessibilityIdentifier("pin_edit.act.expand").accessibilityIdentifier("pin_edit")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    PinSheetTitle(text: String(Copy(model.draft.original == nil ? "txt.pin.create_title" : "txt.pin.edit_title").text.dropFirst(2)))
                        .opacity(model.working ? 0.35 : 1).accessibilityIdentifier("pin_edit.title")
                }.hiddenSharedBackground()
                ToolbarItem(placement: .topBarTrailing) {
                Button { Task { await model.save() } } label: { Image("pin-check").resizable().scaledToFit().frame(width: 18, height: 14).frame(width: 42, height: 42) }
                    .buttonStyle(.plain).glassSurface(.regular.tint(model.bodyIsValid ? Color.green : Color.gray).interactive().asButton(), in: .circle).opacity(model.working ? 0.35 : model.bodyIsValid ? 1 : 0.5).disabled(model.working || model.area == nil)
                    .accessibilityLabel(Copy(model.draft.original == nil ? "txt.pin.create" : "txt.common.save").text).accessibilityIdentifier("pin_edit.act.save")
                }.hiddenSharedBackground()
            }
    }
    private func closeCounter() { withAnimation(PinSheetMotion.counter) { model.counter = nil } }
    private func toggle(_ key: String, asset: String, value: Binding<Bool>) -> some View {
        Toggle(isOn: value) { HStack(spacing: 9) { Image(asset).resizable().scaledToFit().frame(width: 20, height: 20); CopyText(Copy(key)).font(ComponentStyle.rounded(16.6)) } }
            .tint(.green).padding(.horizontal, 16).frame(height: 49)
            .simultaneousGesture(TapGesture().onEnded { closeCounter() })
    }
}

struct PinPlace: View {
    @Bindable var model: PinPresentation
    @State private var camera: MapCameraPosition = .automatic
    @State private var dragging = false
    @State private var landed = true
#if DEBUG
    var sampleDragging = false
#endif
    private var isDragging: Bool {
#if DEBUG
        dragging || sampleDragging
#else
        dragging
#endif
    }
    var body: some View {
        MapReader { proxy in
            GeometryReader { geometry in
                ZStack(alignment: .topLeading) {
                    PlacementMap(camera: $camera, area: model.area, proxy: proxy) {
                        ForEach(Array((model.street?["stickers"].list ?? []).enumerated()), id: \.offset) { _, sticker in
                            if let point = sticker.coordinate { Annotation("", coordinate: point.mapCoordinate, anchor: .bottom) { Image("map-sticker").resizable().frame(width: 28, height: 38) } }
                        }
                        if let candidate = model.candidate {
                            Annotation("", coordinate: candidate.mapCoordinate, anchor: .center) {
                                PinPlacementRing(landed: landed, dragging: isDragging).offset(y: 16).allowsHitTesting(false)
                            }
                            Annotation("", coordinate: candidate.mapCoordinate, anchor: .bottom) {
                                PinMarker(recruiting: model.draft.recruiting, photo: model.photo(model.draftHost), host: model.draftHost["name"].string ?? "", bodyText: model.draft.body,
                                          arrived: [], count: 0, capacity: model.draft.capacityEnabled ? model.draft.capacity : nil, onSelect: {})
                                    .scaleEffect(0.82, anchor: .bottom).opacity(0.55).offset(y: landed ? 0 : -64)

                                    .gesture(DragGesture(coordinateSpace: .named("pin-place-map")).onChanged { value in
                                        dragging = true
                                        if let coordinate = proxy.convert(value.location, from: .local) { model.candidate = .init(latitude: coordinate.latitude, longitude: coordinate.longitude) }
                                    }.onEnded { _ in withAnimation(.spring()) { dragging = false } })
                            }
                        }
                    }
                        .onTapGesture { location in
                            if let coordinate = proxy.convert(location, from: .local) {
                                landed = false; model.candidate = .init(latitude: coordinate.latitude, longitude: coordinate.longitude)
                                Task { @MainActor in
                                    await Task.yield()
                                    withAnimation(.easeOut(duration: 0.46)) { landed = true }
                                }
                            }
                        }.accessibilityIdentifier("pin_place.map")
                    VStack(alignment: .leading, spacing: 12) {
                        Image("pin-place-brand").frame(width: 147, height: 22).opacity(0.4)
                            .frame(maxWidth: .infinity, alignment: .trailing).padding(.bottom, 10)
                        CopyText(Copy("txt.pin.place_guide")).font(ComponentStyle.rounded(18, .semibold)).foregroundStyle(.white.opacity(0.53)).accessibilityIdentifier("pin_place.guide")
                        Button(action: model.finishPlace) { CopyText(Copy("txt.common.done")).font(ComponentStyle.rounded(18, .semibold)).foregroundStyle(.black).frame(maxWidth: .infinity).frame(height: 54) }
                            .buttonStyle(.plain).background(.white.opacity(0.8), in: .rect(cornerRadius: 28)).disabled(!model.canPlace).opacity(model.canPlace ? 1 : 0.45).accessibilityIdentifier("pin_place.act.done")
                    }.padding(.horizontal, 26).padding(.bottom, 18).padding(.top, 150).background { Image("pin-place-shade").resizable().frame(height: 324).frame(maxHeight: .infinity, alignment: .bottom).allowsHitTesting(false) }.frame(maxHeight: .infinity, alignment: .bottom)
                }.coordinateSpace(name: "pin-place-map").onAppear {
                    if let center = model.placeCenter { camera = .camera(MapCamera(centerCoordinate: center.mapCoordinate, distance: 600, pitch: 55)) }
                }
            }
        }.accessibilityIdentifier("pin_place")
    }
}

private struct PinPlacementRing: View {
    let landed: Bool
    let dragging: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var rotating = false
    var body: some View {
        ZStack {
            Circle().fill(.ultraThinMaterial).frame(width: 44, height: 44)
            Circle().fill(.white.opacity(0.13)).overlay { Circle().stroke(.white.opacity(0.6), lineWidth: 4.5) }.frame(width: 44, height: 44)
            Circle().stroke(.white.opacity(0.22), style: StrokeStyle(lineWidth: 5.5, lineCap: .round, dash: [34, 20.978]))
                .frame(width: 70, height: 70).rotationEffect(.degrees(rotating ? 360 : 0))
        }.frame(width: 80, height: 65).scaleEffect(x: 1, y: cos(55 * .pi / 180))
            .scaleEffect(dragging ? 1.5 : landed ? 1 : 1.8).opacity(dragging ? 0.55 : landed ? 1 : 0.2)
            .animation(.easeOut(duration: 0.22), value: dragging)
            .onAppear { if !reduceMotion { withAnimation(.linear(duration: 2.4).repeatForever(autoreverses: false)) { rotating = true } } }
    }
}

extension PinText {
    static func remaining(_ interval: TimeInterval) -> String {
        let minutes = max(0, Int(interval / 60))
        let formats = Copy("txt.format.remaining", String(minutes / 60), String(minutes % 60), String(minutes)).text.components(separatedBy: "\u{3002}")
        let index = minutes >= 60 ? 0 : minutes >= 1 ? 1 : 2
        return formats[index].components(separatedBy: "\u{ff1a}").last ?? ""
    }
}

// PINと運営の場所選択で、同じMapKitと街の境界描画を使う。
struct PlacementMap<Markers: MapContent>: View {
    @Binding var camera: MapCameraPosition
    let area: StreetArea?
    let proxy: MapProxy
    @MapContentBuilder let markers: () -> Markers
    @State private var boundary: [CLLocationCoordinate2D] = []
    @State private var highlight: [CLLocationCoordinate2D] = []
    var body: some View {
        Map(position: $camera) {
            if let area {
                MapPolygon(coordinates: area.vertices.map(\.mapCoordinate)).foregroundStyle(.clear)
                MapPolyline(coordinates: boundary).stroke(Color(white: StreetBoundaryStyle.outerGray).opacity(StreetBoundaryStyle.outerOpacity), style: StrokeStyle(lineWidth: StreetBoundaryStyle.outerWidth, lineCap: .round, lineJoin: .round))
                MapPolyline(coordinates: highlight).stroke(.white.opacity(StreetBoundaryStyle.innerOpacity), style: StrokeStyle(lineWidth: StreetBoundaryStyle.innerWidth, lineCap: .round, lineJoin: .round))
            }
            markers()
        }.mapStyle(.standard(elevation: .realistic, pointsOfInterest: .all, showsTraffic: false))
            .onMapCameraChange { _ in
                guard let area else { return }
                let points = area.vertices.compactMap { proxy.convert($0.mapCoordinate, to: .local) }
                let curve = StreetBoundaryStyle.samples(points)
                let next = curve.compactMap { proxy.convert($0, from: .local) }
                if next.count != boundary.count || zip(next, boundary).contains(where: { abs($0.latitude - $1.latitude) > 1e-8 || abs($0.longitude - $1.longitude) > 1e-8 }) {
                    boundary = next
                    highlight = curve.compactMap { proxy.convert(CGPoint(x: $0.x, y: $0.y + StreetBoundaryStyle.innerOffset), from: .local) }
                }
            }
    }
}
