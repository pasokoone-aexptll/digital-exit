import SwiftUI

// Figma の寸法。業務上の上限ではなく、部品の表示寸法。
enum ComponentStyle {
    static let avatarLimit = 3
    static let tabHeight: CGFloat = 74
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
    let onSelect: () -> Void
    var person: JSONValue? = nil
    @Environment(\.safety) private var safety
    var label: String { withdrawn ? Copy("txt.common.withdrawn_person").text : "@" + name }
    func select() { if !isSelf { if let person { safety?.openPerson(person) } else { onSelect() } } }
    var body: some View {
        Button(action: select) {
            HStack(alignment: .top, spacing: 8) {
                if !nameOnly { photo.resizable().scaledToFill().frame(width: 35, height: 35).clipShape(.rect(cornerRadius: 8)) }
                Text(verbatim: label).font(ComponentStyle.rounded(13.62, .semibold)).foregroundStyle(nameColor)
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
    var more: Int { max(0, total - min(photos.count, ComponentStyle.avatarLimit)) }
    var body: some View {
        HStack(spacing: -15) {
            ForEach(0..<min(photos.count, ComponentStyle.avatarLimit), id: \.self) { index in
                photos[index].resizable().scaledToFill().frame(width: 30, height: 30).clipShape(.circle)
                    .frame(width: 35, height: 35).glassEffect(.regular.tint(Color(white: light ? 1 : 0.04)), in: .circle)
            }
            if more > 0 {
                Text(verbatim: "+\(more)").font(ComponentStyle.rounded(14.66, .semibold)).foregroundStyle(light ? Color.gray : .white)
                    .frame(width: 35, height: 35).glassEffect(.regular.tint(Color(white: light ? 1 : 0.04)), in: .circle)
                    .accessibilityIdentifier("cmp.avatar_stack.more")
            }
        }.frame(height: 37).environment(\.colorScheme, light ? .light : .dark)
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
    @State private var menuPresented = false
    var body: some View {
        Button { menuPresented = true } label: {
            HStack(spacing: 5) {
                Circle().fill(state == .public ? Color(red: 52/255, green: 199/255, blue: 89/255) :
                    state == .ghost ? ComponentStyle.meta : Color(red: 150/255, green: 79/255, blue: 232/255))
                    .frame(width: 14, height: 14)
                Image(systemName: "chevron.down").font(.system(size: 16)).foregroundStyle(light ? Color.gray : .white.opacity(0.72))
                    .frame(width: 19, height: 24)
            }.frame(width: 58, height: 36).glassEffect(.regular.tint(Color(white: light ? 1 : 0.04)), in: .capsule)
                .accessibilityIdentifier(state.identifier)
        }.buttonStyle(.plain)
            .popover(isPresented: $menuPresented) {
                GhostModeMenu(currentGhost: currentGhost) { value in
                    menuPresented = false; onSelect(value)
                }.presentationCompactAdaptation(.popover)
            }
            .environment(\.colorScheme, light ? .light : .dark)
            .accessibilityLabel(state == .switching ? Copy(currentGhost ? "txt.state.switching_to_ghost" : "txt.state.switching_to_public").text : state.label.text).accessibilityIdentifier("cmp.ghost_toggle")
    }
}

// トグルから開くメニューと Debug の見本で同じ内容を使う。
struct GhostModeMenu: View {
    let currentGhost: Bool
    let onSelect: (Bool) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            CopyText(Copy("txt.map.ghost_note"))
                .font(ComponentStyle.rounded(11.73)).foregroundStyle(ComponentStyle.meta)
                .fixedSize(horizontal: false, vertical: true)
            choice(false, Copy("txt.map.mode_public"))
            choice(true, Copy("txt.map.mode_ghost"))
        }.frame(width: 206).padding(.horizontal, 18).frame(height: 190)
            .glassEffect(.regular.tint(Color(white: 0.04)), in: .rect(cornerRadius: 32))
            .environment(\.colorScheme, .dark)
    }
    private func choice(_ ghost: Bool, _ copy: Copy) -> some View {
        Button { onSelect(ghost) } label: {
            HStack(spacing: 10) {
                Image(systemName: "checkmark").opacity(currentGhost == ghost ? 1 : 0).frame(width: 14)
                CopyText(copy)
                Spacer(minLength: 0)
            }.font(ComponentStyle.rounded(14.66, .semibold)).foregroundStyle(.white).frame(height: 32)
        }.buttonStyle(.plain).accessibilityLabel(copy.text)
            .accessibilityAddTraits(currentGhost == ghost ? .isSelected : [])
    }
}

struct Toast: View {
    let copy: Copy
    var retry: (() -> Void)? = nil
    var light = false
    var body: some View {
        HStack(spacing: 0) {
            CopyText(copy).font(ComponentStyle.rounded(12.71))
                .frame(maxWidth: .infinity, alignment: .leading)
            if let retry {
                Button(action: retry) { Text(verbatim: "↻").font(ComponentStyle.rounded(25)).frame(width: 36, height: 36) }
                    .buttonStyle(.plain).accessibilityLabel(Copy("txt.common.retry").text)
                    .accessibilityIdentifier("cmp.toast.act.retry")
            }
        }.foregroundStyle(retry == nil ? .white.opacity(0.78) : Color(white: 0.100473))
            .padding(.horizontal, 10).frame(minHeight: retry == nil ? 38 : 42)
            .frame(maxWidth: 363).glassEffect(.regular.tint(Color(white: light ? 1 : 0.04)), in: .capsule)
            .environment(\.colorScheme, light ? .light : .dark)
            .accessibilityElement(children: .contain).accessibilityIdentifier("cmp.toast")
    }
}

struct ConfirmDialog: View {
    let title: Copy
    let detail: Copy?
    let yes: Copy
    var no = Copy("txt.common.cancel")
    let destructive: Bool
    var stacked = false
    var compact = false
    let onConfirm: () -> Void
    let onCancel: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            CopyText(title).font(.system(size: 17, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: stacked ? (compact ? 256 : 230) : nil, height: stacked && !compact ? 50 : nil, alignment: .topLeading)
                .padding(.horizontal, stacked ? 10 : 0)
            if let detail { CopyText(detail).font(.system(size: 17)) }
            if stacked {
                VStack(spacing: 8) {
                    Button(action: onConfirm) { CopyText(yes).foregroundStyle(destructive ? .red : (compact ? .white : .blue)).frame(maxWidth: .infinity, minHeight: 48) }
                        .buttonStyle(.plain).background(compact && !destructive ? Color.blue : Color.black.opacity(0.07), in: .capsule).accessibilityLabel(yes.text)
                    Button(action: onCancel) { CopyText(no).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 48) }
                        .buttonStyle(.plain).background(.blue, in: .capsule).accessibilityLabel(no.text)
                }.font(ComponentStyle.rounded(17, .semibold)).padding(.top, compact ? 0 : 10)
            } else { HStack {
                Button(action: onCancel) { CopyText(no).frame(maxWidth: .infinity, minHeight: 48) }
                    .buttonStyle(.glass).accessibilityLabel(no.text)
                Button(role: destructive ? .destructive : nil, action: onConfirm) {
                    CopyText(yes).frame(maxWidth: .infinity, minHeight: 48)
                }.buttonStyle(.glassProminent).tint(destructive ? .red : .blue).accessibilityLabel(yes.text)
            } }
        }.padding(14).frame(width: 300).glassEffect(.regular, in: .rect(cornerRadius: 34))
            .environment(\.colorScheme, .light)
            .accessibilityElement(children: .contain).accessibilityIdentifier("cmp.confirm_dialog")
    }
}

struct TabBar: View {
    let selected: MemberTab
    let hasNotifications: Bool
    let onSelect: (MemberTab) -> Void
    var dark: Bool { selected == .map }
    func asset(_ tab: MemberTab) -> String {
        "tab-" + tab.rawValue + (dark ? "-dark" : "") + (tab == selected ? "-selected" : "")
    }
    var body: some View {
        HStack(spacing: ComponentStyle.tabGap) {
            ForEach(MemberTab.allCases, id: \.self) { tab in
                Button { onSelect(tab) } label: {
                    Image(asset(tab)).resizable().frame(width: ComponentStyle.tabIcon, height: ComponentStyle.tabIcon * (tab == .map && tab == selected ? 1.014 : 1))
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
        }.frame(maxWidth: .infinity).frame(height: 36.172).padding(.top, 11.73)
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
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                if recruiting { Image("pin-recruiting-icon").resizable().frame(width: 19, height: 19) }
                Text(verbatim: text).font(ComponentStyle.rounded(16, .medium))
                    .foregroundStyle(presence ? AnyShapeStyle(LinearGradient(colors: [Color(red: 1, green: 80/255, blue: 226/255), .gray], startPoint: .top, endPoint: .bottom)) :
                        recruiting ? AnyShapeStyle(Color.purple) : AnyShapeStyle(Color(white: 89/255)))
            }.padding(.horizontal, 7).padding(.vertical, 5).background(.white.opacity(0.86), in: .capsule)
            Image("bubble-tail").resizable().scaledToFit().frame(width: 13, height: 11, alignment: .top)
        }.shadow(color: .black.opacity(0.35), radius: 2, y: 3)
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
    var body: some View {
        Button(action: onSelect) {
            Group {
                if recruiting {
                    ZStack(alignment: .topLeading) {
                        Text(verbatim: "@\(host) ・ \(count)\(capacity.map { "/\($0)" } ?? "")").font(ComponentStyle.rounded(14.66, .semibold)).foregroundStyle(.white)
                            .offset(x: 31, y: 11).accessibilityIdentifier("cmp.pin_marker.header")
                        ZStack(alignment: .topLeading) {
                            Image("pin-recruiting").resizable().scaledToFill().frame(width: 101, height: 99).clipped()
                                .offset(x: 4, y: -3)
                        }.frame(width: 112, height: 106, alignment: .topLeading).clipped().offset(x: 24, y: 65)
                        MarkerBubble(text: bodyText, recruiting: true).offset(x: 5, y: 36)
                            .accessibilityIdentifier("cmp.pin_marker.bubble")
                        AvatarStack(photos: arrived, total: count).offset(x: 120, y: 54)
                            .accessibilityIdentifier("cmp.pin_marker.arrived")
                    }.frame(width: 236, height: 162).accessibilityIdentifier("cmp.pin_marker.st.recruiting")
                } else {
                    VStack(spacing: 5) {
                        MarkerBubble(text: bodyText).accessibilityIdentifier("cmp.pin_marker.bubble")
                        photo.resizable().scaledToFill().frame(width: 78, height: 78).clipShape(.rect(cornerRadius: 20))
                            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(0.46), lineWidth: 7).padding(6) }
                            .accessibilityIdentifier("cmp.pin_marker.photo")
                    }.accessibilityIdentifier("cmp.pin_marker.st.plain")
                }
            }
        }.buttonStyle(.plain).accessibilityLabel(bodyText).accessibilityIdentifier("cmp.pin_marker")
    }
}

struct PresenceGroup: View {
    let icons: [Image]
    let count: Int
    let opacity: Double
    let onSelect: () -> Void
    var person: JSONValue? = nil
    @Environment(\.safety) private var safety
    var label: Copy { Copy("txt.map.presence_label", String(count)) }
    var body: some View {
        Button(action: onSelect) {
            ZStack(alignment: .topLeading) {
                ZStack {
                    ForEach(Array(icons.enumerated()), id: \.offset) { index, icon in
                        icon.resizable().scaledToFill().frame(width: 58, height: 58).clipShape(.circle)
                            .overlay { Circle().strokeBorder(.white.opacity(0.46), lineWidth: 7).padding(6) }
                            .overlay { Circle().strokeBorder(.black.opacity(0.4), lineWidth: 0.744) }
                            .offset(x: CGFloat(index) * 26 - 13, y: CGFloat(index) * 10 - 5).zIndex(Double(icons.count - index))
                    }
                }.frame(width: 94, height: 65).offset(x: 16, y: 42).accessibilityIdentifier("cmp.presence_group.icons")
                MarkerBubble(text: label.text, presence: true).accessibilityIdentifier("cmp.presence_group.label")
            }.frame(width: 139, height: 112).opacity(opacity).accessibilityIdentifier("cmp.presence_group.opacity")
        }.buttonStyle(.plain).accessibilityLabel(label.text).accessibilityIdentifier("cmp.presence_group")
    }
}
