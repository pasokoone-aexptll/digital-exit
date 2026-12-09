import SwiftUI

// Figma の寸法。業務上の上限ではなく、部品の表示寸法。
enum ComponentStyle {
    static let avatarLimit = 3
    // 下のタブのバーは、アイコンの上の余白を 5 減らす（バーの上の端を 5 下げ、アイコンの位置は変えない。オーナーの指示 2026-12-08）。
    // ホームボタンのある iPhone（SE など。画面の高さ 800 未満）は、上の状態の帯が 20 で、下にホームの線がない。
    // そこでは上の余白と下のタブのバーを、その分だけ詰める（オーナーの指示 2026-12-09）。
    static let homeButton: Bool = MainActor.assumeIsolated { UIScreen.main.bounds.height < 800 }
    static let tabHeight: CGFloat = homeButton ? 59 : 85
    // 設定などのページの、戻るボタンの上の位置（顔認証の iPhone は 62 = 状態の帯のすぐ下）。
    static let screenTop: CGFloat = homeButton ? 26 : 62
    static let tabTop: CGFloat = 10.73
    static let mapMarkerScale: CGFloat = 0.9
    static let tabIcon: CGFloat = 34.11
    static let tabGap: CGFloat = 37.149 + 3  // アイコンの間を3広げる（オーナーの指示 2026-12-08）
    static let badgeSize: CGFloat = 5
    static let badgeX: CGFloat = tabIcon - 7.11
    static let badge = Color(red: 1, green: 0.33420971, blue: 0.33420971)
    static let meta = Color.white.opacity(0.48)
    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

// 設定の下のページの見出し（mock 7）：戻るボタン（左23・上62・48）と同じ高さの真ん中に、画面の真ん中ぞろえで 17 Semibold（SF Rounded）。
struct SettingsTitle: View {
    let copy: Copy
    var body: some View {
        // 少し太く大きく（17 Semibold → 19 Bold。オーナーの指示 2026-12-08）。
        CopyText(copy).font(ComponentStyle.rounded(19, .bold)).foregroundStyle(.black).lineLimit(1)
            .frame(maxWidth: .infinity).frame(height: 48).padding(.horizontal, 80).padding(.top, ComponentStyle.screenTop)
            .allowsHitTesting(false)
    }
}
// 設定の行を押している間、行を少し暗くする（標準の一覧と同じ手ごたえ）。
struct SettingsRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay { Color.black.opacity(configuration.isPressed ? 0.08 : 0).allowsHitTesting(false) }
            .animation(.easeOut(duration: configuration.isPressed ? 0.05 : 0.25), value: configuration.isPressed)
    }
}

struct PersonChip: View {
    let photo: Image
    let name: String
    var withdrawn = false
    var isSelf = false
    var nameOnly = false
    var nameColor: Color = ComponentStyle.meta
    var nameFont: Font = ComponentStyle.rounded(13.62, .semibold)
    let onSelect: () -> Void
    var person: JSONValue? = nil
    // true なら押しても開かない（押すのは外側の行に任せる。行を長押しすると開く：ホームの PIN の行）。
    var tapThrough = false
    @Environment(\.safety) private var safety
    var label: String { withdrawn ? Copy("txt.common.withdrawn_person").text : "@" + name }
    func select() { if !isSelf { if let person { safety?.openPerson(person) } else { onSelect() } } }
    private var content: some View {
        HStack(alignment: .center, spacing: 8) {
            if !nameOnly { photo.resizable().scaledToFill().frame(width: 35, height: 35).clipShape(.rect(cornerRadius: 8)) }
            Text(verbatim: label).font(nameFont).foregroundStyle(nameColor)
        }
        .accessibilityElement(children: .combine)
        .modifier(OptionalIdentifier(identifier: withdrawn ? "cmp.person_chip.st.withdrawn" : nil))
    }
    var body: some View {
        if tapThrough {
            content.accessibilityLabel(label).accessibilityIdentifier("cmp.person_chip")
        } else {
            Button(action: select) { content }.buttonStyle(.plain).accessibilityLabel(label).accessibilityIdentifier("cmp.person_chip")
        }
    }
}

struct OptionalIdentifier: ViewModifier {
    let identifier: String?
    @ViewBuilder func body(content: Content) -> some View {
        if let identifier { content.accessibilityIdentifier(identifier) } else { content }
    }
}

struct AvatarStack: View {
    let photos: [Image]
    let total: Int
    var light = false
    // nil は地図の Glass。Home は置く面と同じ色で縁を描き、影を付けない。
    var surfaceColor: Color? = nil
    var more: Int { max(0, total - min(photos.count, ComponentStyle.avatarLimit)) }
    private var side: CGFloat { surfaceColor == nil ? 35 : 33.971 }
    var body: some View {
        HStack(spacing: surfaceColor == nil ? -15 : -16.356) {
            ForEach(0..<min(photos.count, ComponentStyle.avatarLimit), id: \.self) { index in
                if let surfaceColor {
                    photos[index].resizable().scaledToFill().frame(width: side, height: side).clipShape(.circle)
                        .overlay { Circle().strokeBorder(surfaceColor, lineWidth: 2.516) }
                } else {
                    photos[index].resizable().scaledToFill().frame(width: 30, height: 30).clipShape(.circle)
                        .frame(width: side, height: side).glassSurface(.regular, in: .circle)
                }
            }
            if more > 0 {
                Text(verbatim: "+\(more)").font(ComponentStyle.rounded(surfaceColor == nil ? 14.66 : 17.526, .semibold))
                    .foregroundStyle(.white.opacity(surfaceColor == nil ? 1 : 0.9))
                    .frame(width: side, height: side)
                    .background {
                        if let surfaceColor {
                            Circle().fill(.ultraThinMaterial).overlay { Circle().fill(.black.opacity(0.09)) }
                                .overlay { Circle().strokeBorder(surfaceColor, lineWidth: 2.516) }
                        } else { Circle().fill(.clear).glassSurface(.regular, in: .circle) }
                    }
                    .accessibilityIdentifier("cmp.avatar_stack.more")
            }
        }.environment(\.colorScheme, light ? .light : .dark)
            .accessibilityElement(children: .contain).accessibilityIdentifier("cmp.avatar_stack")
    }
}

enum GhostAppearance: String, CaseIterable {
    case `public`, ghost, switching
    var identifier: String {
        switch self {
        case .public: "cmp.ghost_toggle.st.public"
        case .ghost: "cmp.ghost_toggle.st.ghost"
        case .switching: "cmp.ghost_toggle.st.switching"
        }
    }
    var label: Copy {
        switch self {
        case .public: Copy("txt.map.mode_public")
        case .ghost: Copy("txt.map.mode_ghost")
        case .switching: Copy("txt.state.switching_to_ghost")
        }
    }
}

struct GhostToggle: View {
    let state: GhostAppearance
    let currentGhost: Bool
    let onSelect: (Bool) -> Void
    var light = false
    var body: some View {
        Menu {
            GhostModeMenu(currentGhost: currentGhost, onSelect: onSelect)
        } label: {
            HStack(spacing: 5) {
                Circle().fill(state == .public ? Color(red: 52/255, green: 199/255, blue: 89/255) :
                    state == .ghost ? Color(red: 201/255, green: 201/255, blue: 201/255) : Color(red: 150/255, green: 79/255, blue: 232/255))
                    .frame(width: 14, height: 14)
                Image(systemName: "chevron.down").font(.system(size: 17, weight: .semibold)).foregroundStyle(light ? Color.gray : .white.opacity(0.72))
                    .frame(width: 19, height: 24)
            }.frame(width: 58, height: 36).glassSurface(.regular, in: .capsule)
                .accessibilityIdentifier(state.identifier)
        }.buttonStyle(.plain).menuOrder(.fixed)
            .environment(\.colorScheme, light ? .light : .dark)
            .accessibilityLabel(state == .switching ? Copy(currentGhost ? "txt.state.switching_to_ghost" : "txt.state.switching_to_public").text : state.label.text).accessibilityIdentifier("cmp.ghost_toggle")
    }
}

// トグルから開くメニューと Debug の見本で同じ内容を使う。
struct GhostModeMenu: View {
    let currentGhost: Bool
    let onSelect: (Bool) -> Void
    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { !currentGhost }, set: { _ in onSelect(false) })) {
                Text(verbatim: Copy("txt.map.mode_public").text)
            }
            Toggle(isOn: Binding(get: { currentGhost }, set: { _ in onSelect(true) })) {
                Text(verbatim: Copy("txt.map.mode_ghost").text)
            }
        } header: {
            // Pickerのinline sectionに吸収させず、標準の小さい見出しとして表示。
            Text(verbatim: Copy("txt.map.ghost_note").text)
        }
    }
}

enum ToastStyle {
    static let horizontalPadding: CGFloat = 10
    static let verticalPadding: CGFloat = 8
    static let minimumHeight: CGFloat = 38
    static let lightVerticalPadding: CGFloat = 13
    static let lightMinimumHeight: CGFloat = 48
    static let maximumWidth: CGFloat = 363
    static let actionSide: CGFloat = 22
}

enum ToastMotion {
    static let distance: CGFloat = 12
    static let duration = 0.25
    static let animation = Animation.easeInOut(duration: duration)
    static var transition: AnyTransition {
        .asymmetric(insertion: .offset(y: -distance).combined(with: .opacity),
                    removal: .offset(y: distance).combined(with: .opacity))
        .animation(animation)
    }
}

struct ToastPresentation {
    private(set) var dismissedCopy: Copy?
    func isVisible(_ copy: Copy) -> Bool { dismissedCopy != copy }
    mutating func dismiss(_ copy: Copy) { dismissedCopy = copy }
    mutating func reset() { dismissedCopy = nil }
}

struct Toast: View {
    let copy: Copy
    var retry: (() -> Void)? = nil
    var light = false
    var onClose: (() -> Void)? = nil
    @State private var presentation = ToastPresentation()
    @State private var appeared = false
    var body: some View {
        Group {
            if presentation.isVisible(copy) {
                HStack(alignment: .center, spacing: 10) {
                    CopyText(copy).font(ComponentStyle.rounded(12.71))
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let retry {
                        Button(action: retry) {
                            // 字形の箱の真ん中は矢じりを含むので、円の輪の中心がボタンの真ん中に来るよう、輪で合わせる（オーナーの指示 2026-12-08。
                            // シミュレータの画像で、輪の中心がボタンの中心より約 1.4 下だったので上げる）。
                            Image(systemName: "arrow.clockwise").font(ComponentStyle.rounded(12.71)).offset(y: -1.4)
                        }
                            .buttonStyle(.bordered).buttonBorderShape(.circle).controlSize(.mini)
                            .frame(width: ToastStyle.actionSide, height: ToastStyle.actionSide)
                            .accessibilityLabel(Copy("txt.common.retry").text)
                            .accessibilityIdentifier("cmp.toast.act.retry")
                    } else {
                        CloseButton {
                            withAnimation(ToastMotion.animation) {
                                presentation.dismiss(copy)
                                onClose?()
                            }
                        }.buttonStyle(.bordered).buttonBorderShape(.circle).controlSize(.mini)
                            .frame(width: ToastStyle.actionSide, height: ToastStyle.actionSide)
                            .accessibilityLabel(Copy("txt.common.close").text)
                    }
                }.foregroundStyle(.white.opacity(0.78))
                    // 明るい画面（設定・通知・Home）の知らせは、上下を地図の知らせより広くあける（オーナーの指示 2026-12-08）。
                    .padding(.horizontal, light ? ToastStyle.horizontalPadding + 4 : ToastStyle.horizontalPadding).padding(.vertical, light ? ToastStyle.lightVerticalPadding : ToastStyle.verticalPadding)
                    .frame(minHeight: light ? ToastStyle.lightMinimumHeight : ToastStyle.minimumHeight)
                    .frame(maxWidth: ToastStyle.maximumWidth).glassSurface(.regular, in: .capsule)
                    .environment(\.colorScheme, .dark)
                    .accessibilityElement(children: .contain).accessibilityIdentifier("cmp.toast")
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : -ToastMotion.distance)
                    .transition(ToastMotion.transition)
                    .onAppear { withAnimation(ToastMotion.animation) { appeared = true } }
            }
        }.onChange(of: copy) { _, _ in
            withAnimation(ToastMotion.animation) { presentation.reset() }
        }.transition(ToastMotion.transition)
    }
}

struct ConfirmDialog: View {
    let title: Copy
    let detail: Copy?
    let yes: Copy
    var no = Copy("txt.common.cancel")
    let destructive: Bool
    // 旧呼び出し側の配置指定は受け取るが、標準 alert の配置には適用しない。
    var stacked = false
    var compact = false
    let onConfirm: () -> Void
    let onCancel: () -> Void
    @State private var presented = false
    var body: some View {
        Color.clear
            .accessibilityIdentifier("cmp.confirm_dialog")
            .alert(title.text, isPresented: $presented) {
                Button(no.text, role: .cancel, action: onCancel)
                Button(yes.text, role: .destructive, action: onConfirm)
            } message: {
                if let detail { CopyText(detail) }
            }
            .onAppear { presented = true }
    }
}

struct TabBar: View {
    let selected: MemberTab
    let hasNotifications: Bool
    let onSelect: (MemberTab) -> Void
    var dark: Bool { selected == .map }
    func asset(_ tab: MemberTab) -> String {
        "tab-" + tab.rawValue + (tab == selected ? "-selected" : "")
    }
    var body: some View {
        HStack(spacing: ComponentStyle.tabGap) {
            ForEach(MemberTab.allCases, id: \.self) { tab in
                Button { onSelect(tab) } label: {
                    Image(asset(tab)).renderingMode(.template).resizable().scaledToFit().foregroundStyle(dark ? .white : Color(white: 38/255).opacity(tab == selected ? 1 : 0.28 / 0.7)).frame(width: ComponentStyle.tabIcon, height: ComponentStyle.tabIcon * (tab == .map && tab == selected ? 1.014 : 1))
                        .overlay(alignment: .topLeading) {
                            if tab == .inbox && hasNotifications {
                                RoundedRectangle(cornerRadius: ComponentStyle.badgeSize / 2).fill(ComponentStyle.badge).frame(width: ComponentStyle.badgeSize, height: ComponentStyle.badgeSize)
                                    .offset(x: ComponentStyle.badgeX).accessibilityIdentifier("cmp.tab_bar.inbox_badge")
                            }
                        }
                }.buttonStyle(PressFeedback(scale: 1.25)).accessibilityLabel(tab.label.text)
                    .accessibilityAddTraits(tab == selected ? .isSelected : [])
                    .accessibilityIdentifier(tab.identifier)
            }
        }.frame(maxWidth: .infinity).frame(height: 40.172).padding(.top, ComponentStyle.tabTop)
            .frame(height: ComponentStyle.tabHeight, alignment: .top)
            .background(dark ? Color(white: 27/255) : Color(white: 250/255))
            .overlay(alignment: .top) { Rectangle().fill(dark ? .white.opacity(0.12) : Color(white: 229/255)).frame(height: 0.978) }
            .accessibilityElement(children: .contain).accessibilityIdentifier("cmp.tab_bar")
            .animation(.easeInOut(duration: 0.35), value: selected)
    }
}

// 吹き出しの中の「…」の印（PIN の preview の空のときと、メールを送っている間の吹き出し）。
// animated のときは、3つの点が順に大きく・濃くなる。
struct TypingDots: View {
    var color: Color
    var animated = false
    static let side: CGFloat = 6
    static let spacing: CGFloat = 5
    var body: some View {
        Group {
            if animated {
                TimelineView(.animation) { timeline in
                    let time = timeline.date.timeIntervalSinceReferenceDate
                    dots { index in
                        // 1周 1.2 秒。点ごとに 0.2 秒ずつ遅れて、山なりに大きく・濃くなる。
                        let phase = (time / 1.2 - Double(index) * 0.17).truncatingRemainder(dividingBy: 1)
                        let wave = max(0, sin((phase < 0 ? phase + 1 : phase) * 2 * .pi))
                        return (1 + 0.35 * wave, 0.4 + 0.6 * wave)
                    }
                }
            } else {
                dots { _ in (1, 1) }
            }
        }.padding(.horizontal, 8).frame(minHeight: 21).accessibilityHidden(true)
    }
    private func dots(_ style: @escaping (Int) -> (CGFloat, Double)) -> some View {
        HStack(spacing: Self.spacing) {
            ForEach(0..<3, id: \.self) { index in
                let (scale, opacity) = style(index)
                Circle().fill(color).frame(width: Self.side, height: Self.side).scaleEffect(scale).opacity(opacity)
            }
        }
    }
}

struct MarkerBubble: View {
    let text: String
    var recruiting = false
    var presence = false
    var preview = false
    // preview で本文が3文字以下（空を含む）のときは、文字の代わりに「…」の印を中央に出す（吹き出しの形を崩さない）。
    static let placeholderLimit = 3
    private var placeholder: Bool { preview && text.trimmingCharacters(in: .whitespacesAndNewlines).count <= Self.placeholderLimit }
    var body: some View {
        TriangleBubble(color: .white.opacity(0.86)) {
            HStack(spacing: 4) {
                if recruiting { Image("pin-recruiting-icon").resizable().frame(width: 19, height: 19) }
                if placeholder {
                    TypingDots(color: Color(white: 89/255)).transition(.opacity)
                } else {
                    Text(verbatim: text).font(ComponentStyle.rounded(16, .medium))
                        .foregroundStyle(presence ? AnyShapeStyle(LinearGradient(colors: [Color(red: 1, green: 80/255, blue: 226/255), Color(white: 161/255)], startPoint: .top, endPoint: .bottom)) :
                            recruiting ? AnyShapeStyle(LinearGradient(colors: [Color(red: 80/255, green: 136/255, blue: 1), Color(red: 178/255, green: 0, blue: 1)], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color(white: 89/255)))
                        .contentTransition(.opacity).transition(.opacity)
                }
            }
        }.overlay {
            if preview { BubbleShape(tail: .triangle).stroke(.white, style: StrokeStyle(lineWidth: 1, dash: [3, 3])) }
        }
        // 文字が変わるときは溶けるように、吹き出しの大きさはなめらかに変える。
        .animation(.smooth(duration: 0.25), value: text)
        .animation(.smooth(duration: 0.25), value: placeholder)
    }
}

enum MapPinGeometry {
    static let materialWidth: CGFloat = 101
    static let materialHeight: CGFloat = 99
    static let contactInset: CGFloat = 3
    static var contactAnchor: UnitPoint { UnitPoint(x: 0.5, y: (materialHeight - contactInset) / materialHeight) }
}

extension View {
    // 地図の上の PIN の置き方。実物・作成編集の preview・場所選びの preview で同じにする。
    // Annotation（下端を地点に置く）の中での大きさ。mapPinPosition と同じ見え方にする。
    func mapPinScale(recruiting: Bool, scale: CGFloat) -> some View {
        scaleEffect(scale, anchor: recruiting ? MapPinGeometry.contactAnchor : .bottom)
            .fixedSize()
            .offset(y: recruiting ? MapPinGeometry.contactInset * scale : 0)
    }
    func mapPinPosition(_ point: CGPoint, recruiting: Bool, scale: CGFloat, lift: CGFloat = 0) -> some View {
        scaleEffect(scale, anchor: recruiting ? MapPinGeometry.contactAnchor : .bottom)
            .fixedSize().frame(width: 0, height: 0, alignment: .bottom)
            .position(x: point.x, y: point.y + (recruiting ? MapPinGeometry.contactInset * scale : 0) - lift)
    }
}

// PIN の上の「名前・人数」：吹き出しより広ければ吹き出しと中央をそろえ、狭ければ吹き出しの左から 5 の所に置く。
struct PinHeaderLayout: Layout {
    static let leading: CGFloat = 5
    static let rise: CGFloat = 25
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let header = subviews.first else { return }
        let size = header.sizeThatFits(.unspecified)
        let x = size.width > bounds.width ? bounds.midX - size.width / 2 : bounds.minX + Self.leading
        header.place(at: CGPoint(x: x, y: bounds.minY - Self.rise), anchor: .topLeading, proposal: .unspecified)
    }
}

struct PinMarker: View {
    let recruiting: Bool
    let photo: Image
    let host: String
    let bodyText: String
    let arrived: [Image]
    let count: Int
    let capacity: Int?
    let onSelect: () -> Void
    var preview = false
    private var markerOpacity: Double { preview ? 0.55 : 1 }
    private var showsBubble: Bool { true }
    var body: some View {
        Button(action: onSelect) {
            Group {
                if recruiting {
                    // 素材の下中央の3pt上が接地点。ラベルの寸法は地図の anchor に影響させない。
                    Image("pin-recruiting").resizable().frame(width: MapPinGeometry.materialWidth, height: MapPinGeometry.materialHeight)
                        .opacity(markerOpacity)
                        .overlay(alignment: .top) {
                            if showsBubble { MarkerBubble(text: bodyText, recruiting: true, preview: preview)
                                .overlay(alignment: .topLeading) {
                                    PinHeaderLayout {
                                        Text(verbatim: "\(host) ・ \(count)\(capacity.map { "/\($0)" } ?? "")")
                                            .font(ComponentStyle.rounded(14.66, .semibold)).foregroundStyle(.white)
                                            .fixedSize().accessibilityIdentifier("cmp.pin_marker.header")
                                    }
                                }
                                .overlay(alignment: .bottomTrailing) {
                                    AvatarStack(photos: arrived, total: count)
                                        .alignmentGuide(.trailing) { _ in 43 }
                                        .alignmentGuide(.bottom) { _ in 21 }
                                        .accessibilityIdentifier("cmp.pin_marker.arrived")
                                }
                                .bubblePosition(x: 0, y: MapPinGeometry.contactInset)
                                .accessibilityIdentifier("cmp.pin_marker.bubble")
                            }
                        }
                        .accessibilityIdentifier("cmp.pin_marker.st.recruiting")
                } else {
                    VStack(spacing: 5) {
                        if showsBubble { MarkerBubble(text: bodyText, preview: preview).accessibilityIdentifier("cmp.pin_marker.bubble") }
                        MarkerPhoto(photo: photo).opacity(markerOpacity)
                            .accessibilityIdentifier("cmp.pin_marker.photo")
                    }.accessibilityIdentifier("cmp.pin_marker.st.plain")
                }
            }
        }.scaleEffect(ComponentStyle.mapMarkerScale, anchor: recruiting ? MapPinGeometry.contactAnchor : .bottom)
            .buttonStyle(MapObjectButtonStyle()).accessibilityLabel(bodyText).accessibilityIdentifier("cmp.pin_marker")
    }
}

struct PresenceIcon: View {
    let image: Image
    let side: CGFloat
    var body: some View {
        // PIN の写真と同じ縁：自分をぼかした層＋ガラス、その上に一回り小さい写真。
        BlurRimIcon(photo: image, outer: side, inner: side - 12, outerShape: Circle(), innerShape: Circle())
            .scaleEffect(ComponentStyle.mapMarkerScale)
    }
}

enum PresenceStackGeometry {
    static let side: CGFloat = 58
    // Figma の2枚見本の中心差。人数が増えてもこの幅・高さの中に全員を重ねる。
    static let spread = CGSize(width: 26, height: 10)
    static func offset(index: Int, count: Int) -> CGSize {
        let fraction = count > 1 ? CGFloat(index) / CGFloat(count - 1) : 0
        return CGSize(width: spread.width * fraction, height: spread.height * fraction)
    }
    static func size(count: Int) -> CGSize {
        CGSize(width: side + (count > 1 ? spread.width : 0), height: side + (count > 1 ? spread.height : 0))
    }
}

struct PresenceGroup: View {
    let icons: [Image]
    let count: Int
    let opacity: Double
    let onSelect: () -> Void
    var label: Copy { Copy("txt.map.presence_label", String(count)) }
    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: 0) {
                MarkerBubble(text: label.text, presence: true).accessibilityIdentifier("cmp.presence_group.label")
                ZStack(alignment: .topLeading) {
                    ForEach(Array(icons.enumerated()), id: \.offset) { index, icon in
                        PresenceIcon(image: icon, side: PresenceStackGeometry.side)
                            .offset(PresenceStackGeometry.offset(index: index, count: icons.count))
                            .zIndex(Double(icons.count - index))
                    }
                }.frame(width: PresenceStackGeometry.size(count: icons.count).width,
                        height: PresenceStackGeometry.size(count: icons.count).height, alignment: .topLeading)
                    .accessibilityIdentifier("cmp.presence_group.icons")
            }.fixedSize().opacity(opacity).accessibilityIdentifier("cmp.presence_group.opacity")
        }.buttonStyle(MapObjectButtonStyle()).accessibilityLabel(label.text).accessibilityIdentifier("cmp.presence_group")
    }
}

// 形・尾・内側の余白はこの2部品だけが決める。呼び出し側は中身と色を渡す。
enum BubbleStyle {
    static let curvedHorizontal: CGFloat = 15
    static let curvedVertical: CGFloat = 8
    static let triangleHorizontal: CGFloat = 7
    static let triangleVertical: CGFloat = 5
}
struct CurvedBubble<Content: View>: View {
    var color: Color = .white
    var shadow = false
    @ViewBuilder var content: () -> Content
    var body: some View {
        content().padding(.horizontal, BubbleStyle.curvedHorizontal).padding(.vertical, BubbleStyle.curvedVertical)
            .bubbleSurface(tail: .curved, color: color)
            .shadow(color: .black.opacity(shadow ? 0.12 : 0), radius: 10, y: 6)
    }
}
struct TriangleBubble<Content: View>: View {
    var color: Color = .white
    @ViewBuilder var content: () -> Content
    var body: some View {
        content().padding(.horizontal, BubbleStyle.triangleHorizontal).padding(.vertical, BubbleStyle.triangleVertical)
            .bubbleSurface(tail: .triangle, color: color, shadow: true)
    }
}

// 原点は尾の付け根の中心。配置する側は Alignment.bubbleOrigin を使える。
struct BubbleTail: Equatable {
    let width: CGFloat
    let height: CGFloat
    let leading: CGFloat?
    var curved = false
    static let triangle = BubbleTail(width: 13, height: 11, leading: nil)
    static let curved = BubbleTail(width: 22.5, height: 8.578, leading: 18.5, curved: true)
    func origin(in rect: CGRect) -> CGPoint {
        if curved {
            let radius = min((rect.height - height) / 2, rect.width / 2)
            return CGPoint(x: rect.minX + (radius * (5.69086 / 18.5) + radius + 8 * width / 22.5) / 2,
                           y: rect.maxY - height - radius * (2.5 / 18.5))
        }
        return CGPoint(x: rect.minX + (leading ?? rect.width / 2), y: rect.maxY - height)
    }
}

struct BubbleShape: Shape {
    var tail: BubbleTail = .triangle
    func path(in rect: CGRect) -> Path {
        let origin = tail.origin(in: rect)
        let bottom = rect.maxY - tail.height, radius = min((bottom - rect.minY) / 2, rect.width / 2)
        guard radius > 0 else { return Path() }
        let half = min(tail.width / 2, rect.width / 2)
        let x = min(max(origin.x, rect.minX + half), rect.maxX - radius - half)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + radius, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.minY))
        path.addArc(center: CGPoint(x: rect.maxX - radius, y: rect.minY + radius), radius: radius, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
        if tail.curved {
            let scale = tail.width / 22.5
            let join = rect.minX + radius + 8 * scale
            path.addLine(to: CGPoint(x: join, y: bottom))
            path.addCurve(to: CGPoint(x: join - 9.5 * scale, y: bottom + 4 * scale), control1: CGPoint(x: join - 3.5 * scale, y: bottom), control2: CGPoint(x: join - 6.5 * scale, y: bottom + 1.8571 * scale))
            path.addCurve(to: CGPoint(x: join - 19 * scale, y: bottom + 8.5 * scale), control1: CGPoint(x: join - 16.5 * scale, y: bottom + 9 * scale), control2: CGPoint(x: join - 18.5 * scale, y: bottom + 9 * scale))
            path.addQuadCurve(to: CGPoint(x: join - 19 * scale, y: bottom + 6.5 * scale), control: CGPoint(x: join - 20 * scale, y: bottom + 7.5 * scale))
            let corner = CGPoint(x: rect.minX + radius * (5.69086 / 18.5), y: bottom - radius * (5 / 18.5))
            path.addCurve(to: corner, control1: CGPoint(x: join - 14.6 * scale, y: bottom + 0.5 * scale), control2: CGPoint(x: rect.minX + 8.5 * radius / 18.5, y: bottom - 2.292 * radius / 18.5))
            path.addArc(center: CGPoint(x: rect.minX + radius, y: rect.minY + radius), radius: radius, startAngle: .radians(atan2(corner.y - rect.minY - radius, corner.x - rect.minX - radius)), endAngle: .degrees(270), clockwise: false)
        } else {
            // 本体は角を滑らかにした（continuous）カプセル。尾の三角形と合わせて1つの形にする。
            let body = Path(roundedRect: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: bottom - rect.minY), cornerRadius: radius, style: .continuous)
            var tailPath = Path()
            tailPath.move(to: CGPoint(x: x + half, y: bottom - 2))
            tailPath.addLine(to: CGPoint(x: x + half, y: bottom))
            // Figma の三角形。左辺は垂直、右辺は直線（先端だけ丸い）。
            tailPath.addLine(to: CGPoint(x: x - half + tail.width * (1.64594 / 13), y: bottom + tail.height * (9.60728 / 11)))
            tailPath.addQuadCurve(to: CGPoint(x: x - half, y: bottom + tail.height * (8.84389 / 11)), control: CGPoint(x: x - half, y: bottom + tail.height * (10.1572 / 11)))
            tailPath.addLine(to: CGPoint(x: x - half, y: bottom - 2))
            tailPath.closeSubpath()
            return Path(body.cgPath.union(tailPath.cgPath))
        }
        path.closeSubpath()
        return path
    }
}
private enum BubbleX: AlignmentID { static func defaultValue(in context: ViewDimensions) -> CGFloat { context.width / 2 } }
private enum BubbleY: AlignmentID { static func defaultValue(in context: ViewDimensions) -> CGFloat { context.height } }
extension Alignment {
    static let bubbleOrigin = Alignment(horizontal: HorizontalAlignment(BubbleX.self), vertical: VerticalAlignment(BubbleY.self))
}
extension View {
    func bubblePosition(x: CGFloat, y: CGFloat) -> some View {
        fixedSize().frame(width: 0, height: 0, alignment: .bubbleOrigin).offset(x: x, y: y)
    }
    fileprivate func bubbleSurface(tail: BubbleTail, color: Color = .white, shadow: Bool = false) -> some View {
        padding(.bottom, tail.height)
            .background {
                BubbleShape(tail: tail).fill(color.shadow(.inner(color: .white.opacity(shadow ? 0.72 : 0), radius: 4, y: 4)))
                    .shadow(color: .black.opacity(shadow ? 0.35 : 0), radius: 2, y: 3)
            }
            .alignmentGuide(HorizontalAlignment(BubbleX.self)) { tail.origin(in: CGRect(x: 0, y: 0, width: $0.width, height: $0.height)).x }
            .alignmentGuide(VerticalAlignment(BubbleY.self)) { tail.origin(in: CGRect(x: 0, y: 0, width: $0.width, height: $0.height)).y }
    }
}

struct MarkerPhoto: View {
    let photo: Image
    static let outer: CGFloat = 78
    static let inner: CGFloat = 66
    static let blur: CGFloat = 5.9
    var body: some View {
        // 角の滑らかさ 100%。外側は自分の写真をぼかした層＋ガラス、その上に一回り小さいぼかさない写真。
        BlurRimIcon(photo: photo, outer: Self.outer, inner: Self.inner,
                    outerShape: SmoothRoundedRectangle(radius: 20), innerShape: SmoothRoundedRectangle(radius: 14))
    }
}

// 写真の縁：後ろに同じ写真をぼかして敷き、Liquid Glass を重ね、上に一回り小さい写真を乗せる。
struct BlurRimIcon<Outer: Shape, Inner: Shape>: View {
    let photo: Image
    let outer: CGFloat
    let inner: CGFloat
    let outerShape: Outer
    let innerShape: Inner
    var body: some View {
        ZStack {
            photo.resizable().scaledToFill().frame(width: outer, height: outer)
                .blur(radius: MarkerPhoto.blur, opaque: true).clipShape(outerShape)
            Color.clear.frame(width: outer, height: outer).glassSurface(.regular, in: outerShape)
            photo.resizable().scaledToFill().frame(width: inner, height: inner).clipShape(innerShape)
        }.frame(width: outer, height: outer)
    }
}

// Figma の「角の滑らかさ」（corner smoothing）つきの角丸四角。smoothing 1 = 100%。
struct SmoothRoundedRectangle: Shape {
    var radius: CGFloat
    var smoothing: CGFloat = 1
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let maxLength = min(w, h) / 2
        let r = min(radius, maxLength)
        var s = smoothing
        var p = (1 + s) * r
        if p > maxLength { p = maxLength; s = max(0, p / r - 1) }
        let arcMeasure = 90 * (1 - s)
        let arcLength = sin(arcMeasure / 2 * .pi / 180) * r * sqrt(2)
        let alpha = (90 - arcMeasure) / 2
        let p3p4 = r * tan(alpha / 2 * .pi / 180)
        let beta = 45 * s
        let c = p3p4 * cos(beta * .pi / 180)
        let d = c * tan(beta * .pi / 180)
        let b = (p - arcLength - c - d) / 3
        let a = 2 * b
        // 1つの角の点（角の手前の辺の上を u、内側へ v）。右上から時計回り。
        let corners: [(CGPoint, (CGFloat, CGFloat) -> CGPoint, CGPoint)] = [
            (CGPoint(x: w - p, y: 0), { u, v in CGPoint(x: w - p + u, y: v) }, CGPoint(x: w - r, y: r)),
            (CGPoint(x: w, y: h - p), { u, v in CGPoint(x: w - v, y: h - p + u) }, CGPoint(x: w - r, y: h - r)),
            (CGPoint(x: p, y: h), { u, v in CGPoint(x: p - u, y: h - v) }, CGPoint(x: r, y: h - r)),
            (CGPoint(x: 0, y: p), { u, v in CGPoint(x: v, y: p - u) }, CGPoint(x: r, y: r))
        ]
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + p, y: rect.minY))
        for (start, map, center) in corners {
            let o = CGPoint(x: rect.minX, y: rect.minY)
            func g(_ u: CGFloat, _ v: CGFloat) -> CGPoint { let q = map(u, v); return CGPoint(x: q.x + o.x, y: q.y + o.y) }
            path.addLine(to: CGPoint(x: start.x + o.x, y: start.y + o.y))
            path.addCurve(to: g(a + b + c, d), control1: g(a, 0), control2: g(a + b, 0))
            let arcStart = g(a + b + c, d), arcEnd = g(a + b + c + arcLength, d + arcLength)
            if arcLength > 0.01 {
                let cc = CGPoint(x: center.x + o.x, y: center.y + o.y)
                let theta = arcMeasure * .pi / 180
                let k = 4 / 3 * tan(theta / 4) * r
                func tangent(_ point: CGPoint) -> CGPoint {
                    let dx = point.x - cc.x, dy = point.y - cc.y, len = max(0.0001, hypot(dx, dy))
                    var t = CGPoint(x: -dy / len, y: dx / len)
                    if t.x * (arcEnd.x - arcStart.x) + t.y * (arcEnd.y - arcStart.y) < 0 { t = CGPoint(x: -t.x, y: -t.y) }
                    return t
                }
                let t1 = tangent(arcStart), t2 = tangent(arcEnd)
                path.addCurve(to: arcEnd, control1: CGPoint(x: arcStart.x + t1.x * k, y: arcStart.y + t1.y * k),
                              control2: CGPoint(x: arcEnd.x - t2.x * k, y: arcEnd.y - t2.y * k))
            }
            path.addCurve(to: g(p, p), control1: g(p, d + arcLength + c), control2: g(p, d + arcLength + b + c))
        }
        path.closeSubpath()
        return path
    }
}

// sheet の素材・幅・角丸・toolbar の閉じるボタンは OS に任せる。
struct StandardSheet<Content: View>: View {
    let close: () -> Void
    var beforeClose: AnyView? = nil
    var identifier: String
    var disabled = false
    @ViewBuilder let content: () -> Content
    var body: some View {
        NavigationStack {
            content()
                .toolbar {
                    if let beforeClose {
                        ToolbarItem(placement: .topBarTrailing) { beforeClose }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        CloseButton(action: close)
                            .disabled(disabled)
                            .accessibilityLabel(Copy("txt.common.close").text)
                            .accessibilityIdentifier(identifier)
                    }
                }
        }.nonDimmingSheet()
    }
}

// タブの画面の見出しの置き方。地図の見出し（MapScreen.header）と同じ数にそろえる（オーナーの指示 2026-12-08）：
// ロゴ 94×39 の上端を画面の上から max(安全域+10, 69.7)、左右 20、部品の間 14、部品の高さ 37。
enum TabHeaderStyle {
    static let side: CGFloat = 20
    static let spacing: CGFloat = 14
    static let height: CGFloat = 39
    static let control: CGFloat = 37
    // ホームボタンのある iPhone は、状態の帯（20）のすぐ下から（顔認証の iPhone 向けの下限 69.7 を使わない）。
    static func top(safeTop: CGFloat) -> CGFloat { ComponentStyle.homeButton ? max(safeTop, 20) + 10 : max(safeTop + 10, 69.7) }
}
extension View {
    // 画面の上（安全域を含む）からの見出しの位置。呼び出し側は安全域を無視した画面で使う。
    func tabHeaderPlacement(safeTop: CGFloat) -> some View {
        frame(height: TabHeaderStyle.height).padding(.horizontal, TabHeaderStyle.side).padding(.top, TabHeaderStyle.top(safeTop: safeTop))
    }
}
// タブの画面の上の端：見出しの後ろへ潜った中身を、ぼかして消す。solid まではしっかりぼかし、その下 fade の間で
// なだらかに（始まりと終わりがゆるい曲線で）薄くなって消える（Home・通知・設定で共通。オーナーの指示 2026-12-08）。
struct TopBlurBand: View {
    let solid: CGFloat
    var fade: CGFloat = 84
    private var stops: [Gradient.Stop] {
        let total = solid + fade
        var result: [Gradient.Stop] = [.init(color: .white, location: 0)]
        for step in 0...12 {
            let t = CGFloat(step) / 12
            let eased = t * t * (3 - 2 * t)
            result.append(.init(color: .white.opacity(1 - eased), location: (solid + fade * t) / total))
        }
        return result
    }
    var body: some View {
        Rectangle().fill(.ultraThinMaterial)
            .mask(LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom))
            .frame(height: solid + fade).frame(maxWidth: .infinity).allowsHitTesting(false).accessibilityHidden(true)
    }
}

// 読み込みの間に、要素を順に下から浮かび上がらせる（設定と通知。オーナーの指示 2026-12-08）。
// テストのホストでは動かさない（画像にした比べで、出る前の透明な姿を写さない）。
struct RiseIn: ViewModifier {
    let order: Int
    private static let still = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = RiseIn.still
    func body(content: Content) -> some View {
        content.opacity(shown ? 1 : 0).offset(y: shown ? 0 : 14)
            .onAppear {
                guard !shown else { return }
                if reduceMotion { shown = true; return }
                withAnimation(.smooth(duration: 0.45).delay(Double(min(order, 8)) * 0.06)) { shown = true }
            }
    }
}
extension View {
    func riseIn(_ order: Int) -> some View { modifier(RiseIn(order: order)) }
}
struct DenshinLogo: View {
    var dark = false
    var body: some View {
        Image(dark ? "map-logo" : "home-logo").resizable().scaledToFit()
            .opacity(dark ? 0.53 : 1).frame(width: 94, height: 39)
    }
}

// superassets/電信.svgの字形・外周から作った白い透過素材を地図と共用する。
struct PinBrandLogo: View {
    var body: some View {
        Image("map-logo").renderingMode(.original).resizable().scaledToFit().opacity(0.65)
    }
}

// 呼び出し側はasset名ではなく、このImageをresizableして使う。
extension DefaultStreetIcon {
    // オーナーの素材（灰色の人の形の丸）を、#E3E3E3 の正方形の上に置く。丸の外が抜けて見えないように（オーナーの指示 2026-12-09）。
    @MainActor static let image: Image = {
        guard let icon = UIImage(named: "default-street-icon") else { return Image(uiImage: UIImage()) }
        let bitmap = UIGraphicsImageRenderer(size: icon.size).image { context in
            UIColor(red: 0xE3 / 255, green: 0xE3 / 255, blue: 0xE3 / 255, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: icon.size))
            icon.draw(in: CGRect(origin: .zero, size: icon.size))
        }
        return Image(uiImage: bitmap).renderingMode(.original)
    }()
}

// 上のバーを隠した画面でも、iOS の標準と同じく左の端から指で戻れるようにする。
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }
    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1
    }
}


// 押した感触：押した瞬間に少し大きく・少し薄くし、離すとばねで戻る（Home・通知・下のタブ。オーナーの指示 2026-12-08）。
struct PressFeedback: ButtonStyle {
    var scale: CGFloat = 1.07
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(.rect)
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(configuration.isPressed ? 0.72 : 1)
            .animation(configuration.isPressed ? nil : .spring(response: 0.32, dampingFraction: 0.55), value: configuration.isPressed)
    }
}

// 触ったとき、Liquid Glass のように指へ引っ張られて少し伸び、大きくなる。離すとばねで戻る。
struct GlassTouch: ViewModifier {
    @GestureState private var drag: CGSize?
    private func pull(_ value: CGFloat) -> CGFloat { (value >= 0 ? 1 : -1) * 14 * (1 - 1 / (1 + abs(value) / 90)) }
    func body(content: Content) -> some View {
        let translation = drag ?? .zero
        let pressed = drag != nil
        content
            .scaleEffect(x: pressed ? 1.1 + abs(pull(translation.width)) / 160 : 1, y: pressed ? 1.1 + abs(pull(translation.height)) / 160 : 1)
            .offset(x: pull(translation.width), y: pull(translation.height))
            .animation(.spring(response: 0.3, dampingFraction: 0.55), value: drag)
            .simultaneousGesture(DragGesture(minimumDistance: 0).updating($drag) { value, state, _ in state = value.translation })
    }
}


// Liquid Glass は iOS 26 から。iOS 18〜25 では、同じ形の半透明の素材で代わりに見せる（オーナーの指示 2026-12-09：iOS 18 に対応）。
// 画面からは SwiftUI の glassEffect・glass のボタン・閉じるボタンを直接使わず、ここの部品を使う。

struct GlassStyle {
    var clear = false
    var identity = false
    var tint: Color?
    var interactive = false
    // ボタンの台。iOS 26 より前は、標準のボタン（灰色の塗り、色付きなら色の塗り）にする（オーナーの指示 2026-12-09）。
    var button = false
    static var regular: GlassStyle { GlassStyle() }
    static var clear: GlassStyle { GlassStyle(clear: true) }
    static var identity: GlassStyle { GlassStyle(identity: true) }
    func tint(_ color: Color?) -> GlassStyle { var style = self; style.tint = color; return style }
    func interactive(_ on: Bool = true) -> GlassStyle { var style = self; style.interactive = on; return style }
    func asButton() -> GlassStyle { var style = self; style.button = true; return style }

    @available(iOS 26.0, *)
    var glass: Glass {
        var glass: Glass = identity ? .identity : clear ? .clear : .regular
        if let tint { glass = glass.tint(tint) }
        if interactive { glass = glass.interactive() }
        return glass
    }
}

extension View {
    @ViewBuilder func glassSurface<S: Shape>(_ style: GlassStyle = .regular, in shape: S) -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(style.glass, in: shape)
        } else if style.identity {
            self
        } else if style.button {
            background { shape.fill(style.tint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(Color(uiColor: .tertiarySystemFill))) }
        } else {
            background {
                ZStack {
                    shape.fill(style.clear ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(.regularMaterial))
                    if let tint = style.tint { shape.fill(tint.opacity(0.85)) }
                    shape.stroke(.white.opacity(0.5), lineWidth: 0.5)
                }.shadow(color: .black.opacity(0.08), radius: 6, y: 2)
            }
        }
    }
    @ViewBuilder func glassSurface(_ style: GlassStyle = .regular) -> some View {
        glassSurface(style, in: Capsule())
    }
    // ガラスのボタン（prominent は色の付いたガラス）。iOS 26 より前は標準の bordered に。
    @ViewBuilder func glassButton(prominent: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            if prominent { buttonStyle(.glassProminent) } else { buttonStyle(.glass) }
        } else {
            if prominent { buttonStyle(.borderedProminent) } else { buttonStyle(.bordered) }
        }
    }
}

// 閉じるボタン（iOS 26 の role: .close。より前は × の印）。
struct CloseButton: View {
    let action: () -> Void
    var body: some View {
        if #available(iOS 26.0, *) {
            Button(role: .close, action: action)
        } else {
            Button(action: action) { Image(systemName: "xmark") }
        }
    }
}

extension ToolbarContent {
    // ツールバーの項目のガラスの台を消す（iOS 26 から。より前は台がない）。
    @ToolbarContentBuilder func hiddenSharedBackground() -> some ToolbarContent {
        if #available(iOS 26.0, *) { sharedBackgroundVisibility(.hidden) } else { self }
    }
}

// 入力欄の外を押したら、入力をやめてキーボードを閉じる（オーナーの指示 2026-12-09）。
// 窓に1つだけ置く tap の認識で、ほかの部品の tap・スクロールは奪わない。入力欄そのものを押したときは何もしない。
// 地図のタブ（チャット・PIN の入力）は、地図の側の動きのままにする（paused）。
@MainActor final class OutsideTapDismiss: NSObject, UIGestureRecognizerDelegate {
    static let shared = OutsideTapDismiss()
    var paused = false
    private weak var window: UIWindow?
    func install() {
        guard let window = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.keyWindow, window !== self.window else { return }
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        window.addGestureRecognizer(tap)
        self.window = window
    }
    @objc private func tapped() { window?.endEditing(true) }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard !paused else { return false }
        var view = touch.view
        while let current = view {
            if current is UITextField || current is UITextView { return false }
            view = current.superview
        }
        return true
    }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}
