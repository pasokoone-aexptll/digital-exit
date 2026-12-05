#if DEBUG
import SwiftUI

// Simulator の比較専用。通常起動および Release からは到達しない。
struct ComponentSamples: View {
    let sample: String
    @State private var selected: MemberTab = .home
    @State private var confirmed = false
    @State private var showingDialog = true
    static var requested: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "--p28-sample"), args.indices.contains(index + 1) else { return nil }
        return args[index + 1]
    }
    static var photo: Image {
        let format = UIGraphicsImageRendererFormat(); format.scale = 3
        let image = UIGraphicsImageRenderer(size: CGSize(width: 78, height: 78), format: format).image { c in
            UIColor.systemTeal.setFill(); c.fill(CGRect(x: 0, y: 0, width: 78, height: 78))
            UIColor.systemYellow.setFill(); c.cgContext.fillEllipse(in: CGRect(x: 20, y: 12, width: 38, height: 38))
        }
        return Image(uiImage: image)
    }
    var body: some View {
        if sample.hasPrefix("tab-") {
            TabContainer(selection: $selected, hasNotifications: sample.hasSuffix("badge"))
                .onAppear { selected = MemberTab(rawValue: sample.replacingOccurrences(of: "tab-", with: "").replacingOccurrences(of: "-badge", with: "")) ?? .home }
        } else {
            ZStack {
                Color(white: 0.22).ignoresSafeArea()
                specimen
            }.preferredColorScheme(.light)
        }
    }
    @ViewBuilder var specimen: some View {
        switch sample {
        case "person", "withdrawn":
            PersonChip(photo: Self.photo, name: "sample", withdrawn: sample == "withdrawn", onSelect: {})
        case "avatars", "avatars-more":
            AvatarStack(photos: Array(repeating: Self.photo, count: ComponentStyle.avatarLimit), total: sample == "avatars" ? ComponentStyle.avatarLimit : ComponentStyle.avatarLimit + 2)
        case "public", "ghost", "switching":
            GhostToggle(state: GhostAppearance(rawValue: sample) ?? .public, currentGhost: sample == "ghost", onSelect: { _ in })
        case "menu", "menu-ghost":
            List {
                GhostModeMenu(currentGhost: sample == "menu-ghost", onSelect: { _ in })
            }.scrollDisabled(true).frame(width: 300, height: 260)
        case "toast", "toast-retry":
            Toast(copy: Copy(sample == "toast" ? "txt.state.offline" : "txt.common.failed"), retry: sample == "toast" ? nil : {})
        case "dialog", "dialog-red":
            if showingDialog {
                ConfirmDialog(title: Copy("txt.exit.title"), detail: Copy("txt.exit.detail"), yes: Copy("txt.exit.confirm"), destructive: sample == "dialog-red", onConfirm: { confirmed = true; showingDialog = false }, onCancel: { showingDialog = false })
            }
        case "plain", "recruiting":
            PinMarker(recruiting: sample == "recruiting", photo: Self.photo, host: "sample", bodyText: Copy("txt.common.saved").text,
                      arrived: Array(repeating: Self.photo, count: ComponentStyle.avatarLimit), count: 5, capacity: 12, onSelect: {})
        case "presence", "presence-faded":
            PresenceGroup(icons: [Self.photo, Self.photo], count: 2, opacity: sample == "presence" ? 1 : 0.5, onSelect: {})
        default:
            LoadContent(state: loadState, retry: {}) { value in Text(verbatim: value).foregroundStyle(.white) }.padding(15)
        }
    }
    var loadState: LoadPresentation<String> {
        switch sample {
        case "loading": .loading
        case "empty": .empty(Copy("txt.home.empty"))
        case "offline": .offline(Copy("txt.common.saved").text)
        case "ready": .ready(Copy("txt.common.saved").text)
        default: .error(Copy("txt.common.failed"))
        }
    }
}
#endif
