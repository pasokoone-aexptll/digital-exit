#if DEBUG
import SwiftUI

// Simulator の比較専用。通常起動および Release からは到達しない。
struct ComponentSamples: View {
    let sample: String
    @State private var selected: MemberTab = .home
    @State private var confirmed = false
    @State private var showingDialog = true
    @State private var selectedGhost: Bool?
    @State private var retries = 0
    @State private var draftBody = Copy("txt.common.saved").text
    @State private var draftRecruiting = true
    @State private var sheetVisible = false
    @State private var backgroundTaps = 0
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
            GhostToggle(state: sample == "switching" ? .switching : (selectedGhost ?? (sample == "ghost") ? .ghost : .public),
                        currentGhost: selectedGhost ?? (sample == "ghost"), onSelect: { selectedGhost = $0 })
        case "menu", "menu-ghost":
            GhostToggle(state: sample == "menu-ghost" ? .ghost : .public, currentGhost: sample == "menu-ghost", onSelect: { selectedGhost = $0 })
        case "toast", "toast-retry":
            Toast(copy: Copy(sample == "toast" ? "txt.state.offline" : "txt.common.failed"), retry: sample == "toast" ? nil : { retries += 1 })
                .accessibilityValue(String(retries))
        case "dialog", "dialog-red":
            if showingDialog {
                ConfirmDialog(title: Copy("txt.exit.title"), detail: Copy("txt.exit.detail"), yes: Copy("txt.exit.confirm"), destructive: sample == "dialog-red", onConfirm: { confirmed = true; showingDialog = false }, onCancel: { showingDialog = false })
            }
        case "plain", "recruiting":
            PinMarker(recruiting: sample == "recruiting", photo: Self.photo, host: "sample", bodyText: Copy("txt.common.saved").text,
                      arrived: Array(repeating: Self.photo, count: ComponentStyle.avatarLimit), count: 5, capacity: 12, onSelect: {})
        case "default-icon":
            DefaultStreetIcon.image.resizable().scaledToFit().frame(width: 100, height: 100)
        case "logos":
            VStack(spacing: 30) {
                DenshinLogo()
                DenshinLogo(dark: true)
                PinBrandLogo().frame(width: 62, height: 24)
                AuthLogo(width: 112)
            }
        case "preview":
            VStack(spacing: 48) {
                PinMarker(recruiting: draftRecruiting, photo: Self.photo, host: "sample", bodyText: draftBody,
                          arrived: [], count: 0, capacity: 4, onSelect: {}, preview: true)
                TextField(Copy("txt.pin.body_placeholder").text, text: $draftBody)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .accessibilityIdentifier("fixture.preview.body")
                Toggle(isOn: $draftRecruiting) { CopyText(Copy("txt.pin.recruit_label")) }
                    .accessibilityIdentifier("fixture.preview.recruiting")
            }.padding(30)
        case "sheet":
            VStack {
                Button { backgroundTaps += 1 } label: { CopyText(Copy("txt.common.retry")) }
                    .accessibilityIdentifier("fixture.sheet.background")
                    .accessibilityValue(String(backgroundTaps))
                Spacer()
                Button { sheetVisible = true } label: { CopyText(Copy("txt.pin.create_title")) }
                    .accessibilityIdentifier("fixture.sheet.open")
            }.padding(.vertical, 100)
                .sheet(isPresented: $sheetVisible) {
                    StandardSheet(close: { sheetVisible = false }, identifier: "fixture.sheet.close") {
                        Color.clear.accessibilityIdentifier("fixture.sheet.content")
                    }.presentationDetents([.height(320), .large]).presentationDragIndicator(.visible)
                }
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
