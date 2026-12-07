import SwiftUI

// Figma の寸法。業務上の上限ではなく、部品の表示寸法。
enum ComponentStyle {
    static let avatarLimit = 3
    static let tabHeight: CGFloat = 74 + 4 + 8
    static let tabIcon: CGFloat = 30.11
    static let tabGap: CGFloat = 37.149
    static let badgeSize: CGFloat = 5
    static let badgeX: CGFloat = 23
    static let badge = Color(red: 1, green: 0.33420971, blue: 0.33420971)
    static let meta = Color.white.opacity(0.48)
    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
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
    @Environment(\.safety) private var safety
    var label: String { withdrawn ? Copy("txt.common.withdrawn_person").text : "@" + name }
    func select() { if !isSelf { if let person { safety?.openPerson(person) } else { onSelect() } } }
    var body: some View {
        Button(action: select) {
            HStack(alignment: .center, spacing: 8) {
                if !nameOnly { photo.resizable().scaledToFill().frame(width: 35, height: 35).clipShape(.rect(cornerRadius: 8)) }
                Text(verbatim: label).font(nameFont).foregroundStyle(nameColor)
            }
            .accessibilityElement(children: .combine)
            .modifier(OptionalIdentifier(identifier: withdrawn ? "cmp.person_chip.st.withdrawn" : nil))
        }.buttonStyle(.plain).accessibilityLabel(label).accessibilityIdentifier("cmp.person_chip")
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
                        .frame(width: side, height: side).glassEffect(.regular, in: .circle)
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
                        } else { Circle().fill(.clear).glassEffect(.regular, in: .circle) }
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
    static let ghostColor = Color(red: 201/255, green: 201/255, blue: 201/255)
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
                    state == .ghost ? Self.ghostColor : Color(red: 150/255, green: 79/255, blue: 232/255))
                    .frame(width: 14, height: 14)
                Image(systemName: "chevron.down").font(.system(size: 17, weight: .semibold)).foregroundStyle(light ? Color.gray : .white.opacity(0.72))
                    .frame(width: 19, height: 24)
            }.frame(width: 58, height: 36).glassEffect(.regular, in: .capsule)
                .accessibilityIdentifier(state.identifier)
        }.buttonStyle(.plain)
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
            Button {} label: { CopyText(Copy("txt.map.ghost_note")) }
                .disabled(true)
            Picker(selection: Binding(get: { currentGhost }, set: { onSelect($0) })) {
                CopyText(Copy("txt.map.mode_public")).tag(false)
                CopyText(Copy("txt.map.mode_ghost")).tag(true)
            } label: { CopyText(Copy("txt.map.mode_public")) }
                .pickerStyle(.inline)
        }
    }
}

enum ToastStyle {
    static let horizontalPadding: CGFloat = 10
    static let verticalPadding: CGFloat = 8
    static let minimumHeight: CGFloat = 38
    static let maximumWidth: CGFloat = 363
    static let actionSide: CGFloat = 22
}

enum ToastMotion {
    static let distance: CGFloat = 12
    static let duration: TimeInterval = 0.25
    static let animation = Animation.easeInOut(duration: duration)
    static func offset(appearing: Bool) -> CGFloat { appearing ? -distance : distance }
    static var transition: AnyTransition { .asymmetric(
        insertion: .offset(y: offset(appearing: true)).combined(with: .opacity),
        removal: .offset(y: offset(appearing: false)).combined(with: .opacity)) }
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
                        Button(action: retry) { Image(systemName: "arrow.clockwise").font(ComponentStyle.rounded(12.71)) }
                            .buttonStyle(.bordered).buttonBorderShape(.circle).controlSize(.mini)
                            .frame(width: ToastStyle.actionSide, height: ToastStyle.actionSide)
                            .accessibilityLabel(Copy("txt.common.retry").text)
                            .accessibilityIdentifier("cmp.toast.act.retry")
                    } else {
                        Button(role: .close) {
                            withAnimation(ToastMotion.animation) {
                                presentation.dismiss(copy)
                                onClose?()
                            }
                        }.buttonStyle(.bordered).buttonBorderShape(.circle).controlSize(.mini)
                            .frame(width: ToastStyle.actionSide, height: ToastStyle.actionSide)
                            .accessibilityLabel(Copy("txt.common.close").text)
                    }
                }.foregroundStyle(.white.opacity(0.78))
                    .padding(.horizontal, ToastStyle.horizontalPadding).padding(.vertical, ToastStyle.verticalPadding)
                    .frame(minHeight: ToastStyle.minimumHeight)
                    .frame(maxWidth: ToastStyle.maximumWidth).glassEffect(.regular, in: .capsule)
                    .environment(\.colorScheme, .dark)
                    .accessibilityElement(children: .contain).accessibilityIdentifier("cmp.toast")
                    .transition(ToastMotion.transition)
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : ToastMotion.offset(appearing: true))
                    .onAppear { withAnimation(ToastMotion.animation) { appeared = true } }
            }
        }.onChange(of: copy) { _, _ in
            withAnimation(ToastMotion.animation) { presentation.reset() }
        }
        .transition(ToastMotion.transition)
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
                }.buttonStyle(.plain).accessibilityLabel(tab.label.text)
                    .accessibilityAddTraits(tab == selected ? .isSelected : [])
                    .accessibilityIdentifier(tab.identifier)
            }
        }.frame(maxWidth: .infinity).frame(height: 36.172).padding(.top, 11.73 + 4)
            .frame(height: ComponentStyle.tabHeight, alignment: .top)
            .background(dark ? Color(white: 27/255) : Color(white: 250/255))
            .overlay(alignment: .top) { Rectangle().fill(dark ? .white.opacity(0.12) : Color(white: 229/255)).frame(height: 0.978) }
            .accessibilityElement(children: .contain).accessibilityIdentifier("cmp.tab_bar")
    }
}

struct MarkerBubble: View {
    let text: String
    var recruiting = false
    var presence = false
    var preview = false
    var body: some View {
        TriangleBubble(color: .white.opacity(0.86)) {
            HStack(spacing: 4) {
                if recruiting {
                    Image("pin-recruiting-icon").renderingMode(preview ? .template : .original)
                        .resizable().frame(width: 19, height: 19).foregroundStyle(.white)
                }
                Text(verbatim: text).font(ComponentStyle.rounded(16, .medium))
                    .foregroundStyle(presence ? AnyShapeStyle(LinearGradient(colors: [Color(red: 1, green: 80/255, blue: 226/255), Color(white: 161/255)], startPoint: .top, endPoint: .bottom)) :
                        recruiting ? AnyShapeStyle(LinearGradient(colors: [Color(red: 80/255, green: 136/255, blue: 1), Color(red: 178/255, green: 0, blue: 1)], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color(white: 89/255)))
            }
        }.overlay {
            if preview { BubbleShape(tail: .triangle).stroke(.white, style: StrokeStyle(lineWidth: 1, dash: [3, 3])) }
        }
    }
}

enum MapPinGeometry {
    static let materialWidth: CGFloat = 101
    static let materialHeight: CGFloat = 99
    static let contactInset: CGFloat = 3
    static var contactAnchor: UnitPoint { UnitPoint(x: 0.5, y: (materialHeight - contactInset) / materialHeight) }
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
    var showsBubble: Bool { !preview || !bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var body: some View {
        Button(action: onSelect) {
            Group {
                if recruiting {
                    // 素材の下中央の3pt上が接地点。ラベルの寸法は地図の anchor に影響させない。
                    Image("pin-recruiting").resizable().frame(width: MapPinGeometry.materialWidth, height: MapPinGeometry.materialHeight)
                        .opacity(markerOpacity)
                        .overlay(alignment: .top) {
                            if showsBubble {
                                MarkerBubble(text: bodyText, recruiting: true, preview: preview)
                                    .overlay(alignment: .topLeading) {
                                        GeometryReader { geometry in
                                            Text(verbatim: "@\(host) ・ \(count)\(capacity.map { "/\($0)" } ?? "")")
                                                .font(ComponentStyle.rounded(14.66, .semibold)).foregroundStyle(.white)
                                                .fixedSize().offset(x: (geometry.size.height - BubbleTail.triangle.height) / 2, y: -25)
                                                .opacity(markerOpacity)
                                                .accessibilityIdentifier("cmp.pin_marker.header")
                                        }
                                    }
                                    .overlay(alignment: .bottomTrailing) {
                                        AvatarStack(photos: arrived, total: count).opacity(markerOpacity)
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
        }.buttonStyle(PinMarkerButtonStyle()).accessibilityLabel(bodyText).accessibilityIdentifier("cmp.pin_marker")
    }
}

// yumegaoka/useTapPulse: 押し始めに100msで1.14倍、その後ばねで戻す。
enum PinTapMotion {
    static let peak = 1.14
    static let rise = 0.1
}
struct PinMarkerButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(PinMarkerPulse(pressed: configuration.isPressed))
    }
}
private struct PinMarkerPulse: ViewModifier {
    let pressed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revision = 0
    func body(content: Content) -> some View {
        content.phaseAnimator([false, true, false], trigger: revision) { view, enlarged in
            view.scaleEffect(reduceMotion ? 1 : enlarged ? PinTapMotion.peak : 1)
        } animation: { enlarged in
            enlarged ? .easeInOut(duration: PinTapMotion.rise) : .spring(response: 0.3, dampingFraction: 0.7)
        }
        .onChange(of: pressed) { _, value in
            if value { UISelectionFeedbackGenerator().selectionChanged(); revision += 1 }
        }
    }
}

struct PresenceIcon: View {
    let image: Image
    let side: CGFloat
    var body: some View {
        ZStack {
            // Figma の BACKGROUND_BLUR はリングの背面だけ。顔そのものはぼかさない。
            Circle().fill(.ultraThinMaterial)
                .overlay { Circle().fill(.white.opacity(0.46)) }
            image.resizable().scaledToFill().frame(width: side - 12, height: side - 12).clipShape(.circle)
        }.foregroundStyle(DefaultStreetIcon.color).frame(width: side, height: side).clipShape(.circle)
            .overlay { Circle().strokeBorder(.black.opacity(0.4), lineWidth: 0.744) }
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
    @ViewBuilder var content: () -> Content
    var body: some View {
        content().padding(.horizontal, BubbleStyle.curvedHorizontal).padding(.vertical, BubbleStyle.curvedVertical)
            .bubbleSurface(tail: .curved, color: color, shadow: false)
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
            path.addLine(to: CGPoint(x: x + half, y: bottom))
            // Figma の三角形。左辺は垂直、右辺は直線（先端だけ丸い）。
            path.addLine(to: CGPoint(x: x - half + tail.width * (1.64594 / 13), y: bottom + tail.height * (9.60728 / 11)))
            path.addQuadCurve(to: CGPoint(x: x - half, y: bottom + tail.height * (8.84389 / 11)), control: CGPoint(x: x - half, y: bottom + tail.height * (10.1572 / 11)))
            path.addLine(to: CGPoint(x: x - half, y: bottom))
            path.addLine(to: CGPoint(x: rect.minX + radius, y: bottom))
            path.addArc(center: CGPoint(x: rect.minX + radius, y: rect.minY + radius), radius: radius, startAngle: .degrees(90), endAngle: .degrees(270), clockwise: false)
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
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 20).fill(.ultraThinMaterial)
                .overlay { RoundedRectangle(cornerRadius: 20).fill(.white.opacity(0.46)) }
            photo.resizable().scaledToFill().frame(width: Self.inner, height: Self.inner).clipShape(.rect(cornerRadius: 14))
        }.frame(width: Self.outer, height: Self.outer).clipShape(.rect(cornerRadius: 20))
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
                        Button(role: .close, action: close)
                            .disabled(disabled)
                            .accessibilityLabel(Copy("txt.common.close").text)
                            .accessibilityIdentifier(identifier)
                    }
                }
        }
    }
}

// 既存の減算マスクは素材から分離し、オーナー SVG に重ねる。
struct DenshinCutout: View {
    var asset = "map-logo"
    var body: some View {
        Image(asset).renderingMode(.template).resizable().scaledToFit()
            .foregroundStyle(.white)
            .mask { Image("denshin-cutout-mask").resizable().scaledToFit() }
    }
}

struct DenshinLogo: View {
    var dark = false
    var body: some View {
        Group {
            if dark { DenshinCutout() }
            else { Image("home-logo").resizable().scaledToFit() }
        }.opacity(dark ? 0.53 : 1).frame(width: 94, height: 39)
    }
}

// オーナーの電信 SVG を、既存の寸法・合成濃度で描く。
struct PinBrandLogo: View {
    var body: some View {
        DenshinCutout(asset: "pin-logo").opacity(0.65)
    }
}
