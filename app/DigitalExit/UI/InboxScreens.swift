import SwiftUI
import UserNotifications

struct LiveInboxScreen: View {
    let session: AppSession
    let pins: PinPresentation?
    @Binding var selection: MemberTab
    var bottomBar: AnyView
    var reselect = 0
    @State private var model: InboxPresentation
    @State private var push: InboxPushPresentation
    @Environment(\.scenePhase) private var phase
    init(session: AppSession, pins: PinPresentation?, selection: Binding<MemberTab>, bottomBar: AnyView, reselect: Int = 0) {
        self.session = session; self.pins = pins; _selection = selection; self.bottomBar = bottomBar; self.reselect = reselect
        let model = InboxPresentation(signals: session.signals, offline: { session.connection.offline }, api: session.api)
        model.fetchImage = { try await session.mapImage($0) }
        _model = State(initialValue: model)
        _push = State(initialValue: InboxPushPresentation(status: {
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            switch settings.authorizationStatus {
            case .notDetermined: return .notDetermined
            case .denied: return .denied
            default: return .allowed
            }
        }, request: { try await PhonePushDevice.shared.permission(request: true) }, settings: {
            if let url = URL(string: UIApplication.openSettingsURLString) { await UIApplication.shared.open(url) }
        }, register: { session.push?.foreground(homeOpened: true) }))
    }
    var body: some View {
        InboxScreen(model: model, push: push, openTarget: {
            Task { await model.openTarget(pin: { pin in
                selection = .map; await pins?.open(pin)
            }, chat: { selection = .map }) }
        }, bottomBar: bottomBar)
        // 通知のタブをもう一度押したら、詳細から一覧へ戻る。
        .onChange(of: reselect) { _, _ in model.back() }
        .task { await model.refresh(); await push.refresh() }
        .onChange(of: session.signals.notificationRevision) { _, _ in Task { await model.updated() } }
        .onChange(of: session.push?.refreshNotifications) { _, _ in model.back() }
        .onChange(of: phase) { _, value in if value == .active { Task { await push.refresh() } } }
    }
}

enum InboxStyle {
    static let rowSpacing: CGFloat = 10
    static let titleSpacing: CGFloat = 10
    static let timeSpacing: CGFloat = 10
}

struct InboxScreen: View {
    @Bindable var model: InboxPresentation
    @Bindable var push: InboxPushPresentation
    var openTarget: () -> Void
    var bottomBar: AnyView
    var now: Date = Date()
    var initialScrollDay: Date? = nil
    @State private var headingPositions: [Date: CGFloat] = [:]
    private var pinnedDay: Date? { headingPositions.filter { $0.value <= 1 }.keys.sorted(by: >).last }
    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                // 一覧から詳細へは、標準の push（右から入り、前の画面は少し左へずれて暗くなる。指で戻れる）。
                NavigationStack {
                    list.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .animation(.easeInOut(duration: 0.2), value: model.load.stateKey)
                        .animation(.easeInOut(duration: 0.2), value: model.items.isEmpty)
                        .ignoresSafeArea(.container, edges: .top)
                        .containerBackground(Color(white: 242/255), for: .navigation)
                        .toolbar(.hidden, for: .navigationBar)
                        .navigationDestination(item: Binding(get: { model.selected }, set: { if $0 == nil { model.back() } })) { item in
                            InboxDetail(model: model, item: item, openTarget: openTarget)
                                .ignoresSafeArea(.container, edges: .top)
                                .containerBackground(Color(white: 246/255), for: .navigation)
                                .toolbar(.hidden, for: .navigationBar)
                        }
                }
                bottomBar
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }.ignoresSafeArea().preferredColorScheme(.light)
    }
    private var list: some View {
        VStack(spacing: 0) {
            // 見出しは地図・Home と同じ置き方（TabHeaderStyle）。「通知」の吹き出しはロゴの右下に重ねる（mock 7/通知）。
            ZStack(alignment: .topLeading) {
                DenshinLogo()
                CurvedBubble {
                    CopyText(Copy("txt.inbox.title")).font(ComponentStyle.rounded(16, .semibold)).foregroundStyle(Color.green)
                }.fixedSize().accessibilityIdentifier("inbox.title").offset(x: 53, y: 17)
                if let day = pinnedDay {
                    dayHeading(day).offset(x: 147, y: 4)
                }
            }.frame(maxWidth: .infinity, alignment: .topLeading).tabHeaderPlacement(safeTop: 0).padding(.bottom, 32)
            if push.showEnable {
                InboxPushCard(push: push).padding(.horizontal, 25)
            }
            if !push.showEnable, !model.items.isEmpty { Color.clear.frame(height: 48) }
            if let notice = push.notice { CopyText(notice) }
            if model.load.stateKey == "st.offline" {
                Toast(copy: Copy("txt.common.offline_read"), retry: { Task { await model.refresh() } }, light: true).padding(.horizontal, 25)
            }
            if model.items.isEmpty {
                emptyContent
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(model.days()) { day in
                                Section {
                                    ForEach(day.items) { item in
                                        InboxRow(item: item, image: item.value["actor"].storageImage().flatMap { model.images[$0] }, now: now) { model.open(item) }
                                            .padding(.bottom, InboxStyle.rowSpacing)
                                            .riseIn(model.items.firstIndex(where: { $0.id == item.id }) ?? 0)
                                    }
                                    Color.clear.frame(height: 29)
                                } header: {
                                    dayHeading(day.id).opacity(pinnedDay == day.id ? 0 : 1).frame(height: 36, alignment: .topLeading).padding(.bottom, 8)
                                        .id(day.id).background(GeometryReader { geo in
                                            Color.clear.preference(key: InboxHeadingPositions.self, value: [day.id: geo.frame(in: .named("inboxScroll")).minY])
                                        })
                                }
                            }
                        }.padding(.horizontal, 26).padding(.top, 12).padding(.bottom, initialScrollDay == nil ? 16 : 852)
                    }.coordinateSpace(name: "inboxScroll").scrollIndicators(.hidden)
                        .onPreferenceChange(InboxHeadingPositions.self) { headingPositions = $0 }
                        .onChange(of: model.items, initial: true) { _, _ in
                            if let initialScrollDay { Task { @MainActor in
                                await Task.yield(); proxy.scrollTo(initialScrollDay, anchor: .top)
                            } }
                        }
                }
            }
        }.accessibilityIdentifier(model.load.stateKey).accessibilityIdentifier("inbox")
    }
    private func dayHeading(_ date: Date) -> some View {
        Text(verbatim: InboxPresentation.heading(date, now: now)).font(ComponentStyle.rounded(24, .semibold))
            .foregroundStyle(Color(white: 199/255)).accessibilityIdentifier("inbox.day_heading")
    }
    private var emptyContent: some View {
        GeometryReader { geo in
            if model.load.stateKey == "st.loading" { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
            else {
                VStack(spacing: 0) {
                    ExitArtwork(width: 150, animated: true).scaleEffect(264/150, anchor: .top).frame(height: 292, alignment: .top)
                    CopyText(Copy(model.load.stateKey == "st.error" ? "txt.common.failed" : "txt.inbox.empty"))
                        .font(ComponentStyle.rounded(14, .semibold)).foregroundStyle(Color(white: 199/255)).multilineTextAlignment(.center)
                        .modifier(OptionalIdentifier(identifier: model.load.stateKey == "st.error" ? nil : "inbox.st.empty"))
                    if model.load.stateKey == "st.error" {
                        AuthButton(copy: Copy("txt.common.retry")) { Task { await model.refresh() } }.frame(width: 196).padding(.top, 52)
                    }
                }.frame(maxWidth: .infinity).padding(.horizontal, 30).padding(.top, max(0, 268 - (push.showEnable ? 170 : 132)))
            }
        }
    }
}
private struct InboxHeadingPositions: PreferenceKey {
    static let defaultValue: [Date: CGFloat] = [:]
    static func reduce(value: inout [Date: CGFloat], nextValue: () -> [Date: CGFloat]) { value.merge(nextValue(), uniquingKeysWith: { _, new in new }) }
}
struct InboxRow: View {
    let item: InboxItem
    let image: UIImage?
    let now: Date
    let open: () -> Void
    var body: some View {
        Button(action: open) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: InboxStyle.timeSpacing) {
                    VStack(alignment: .leading, spacing: InboxStyle.titleSpacing) {
                        CopyText(item.text).font(ComponentStyle.rounded(17, .semibold)).foregroundStyle(.black).fixedSize(horizontal: false, vertical: true)
                        if item.isPin { Text(verbatim: item.body).font(ComponentStyle.rounded(14, .semibold)).foregroundStyle(Color(white: 158/255)).lineLimit(1) }
                    }.frame(maxWidth: .infinity, alignment: .leading).accessibilityIdentifier("inbox.items.row.text")
                    Text(verbatim: ChatDate.text(item.created, key: "txt.format.time", now: now))
                        .font(ComponentStyle.rounded(12, .semibold)).foregroundStyle(Color(white: 158/255)).accessibilityIdentifier("inbox.items.row.time")
                }
                Group {
                    if let image { Image(uiImage: image).resizable().scaledToFill() }
                    else { Image(systemName: item.kind == "mention" ? "at" : item.kind == "report_handled" ? "checkmark" : "mappin").foregroundStyle(.gray) }
                }.frame(width: 30, height: 30).clipShape(.circle).accessibilityIdentifier("inbox.items.row.icon")
            }.contentShape(.rect)
        }.buttonStyle(.plain).accessibilityIdentifier("inbox.items.row.act.open")
    }
}
struct InboxDetail: View {
    @Bindable var model: InboxPresentation
    let item: InboxItem
    let openTarget: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: model.back) { Image(systemName: "chevron.left").font(.system(size: 22)).frame(width: 34, height: 34) }
                .buttonStyle(.glass).buttonBorderShape(.circle).foregroundStyle(.black).disabled(model.working)
                .accessibilityLabel(Copy("txt.common.back").text).accessibilityIdentifier("inbox_detail.act.back")
                .padding(.leading, 23).padding(.top, 62)
            ScrollView {
                VStack(spacing: 0) {
                    CopyText(item.text).font(ComponentStyle.rounded(26, .semibold)).frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 40).accessibilityIdentifier("inbox_detail.text")
                    HStack(alignment: .center, spacing: 12) {
                        Text(verbatim: item.body).font(ComponentStyle.rounded(17, .semibold))
                            .frame(maxWidth: .infinity, alignment: .leading).accessibilityIdentifier("inbox_detail.pin_body")
                        if model.canOpenTarget {
                            AuthButton(copy: Copy("txt.inbox.open_target"), tint: .green, action: openTarget).frame(width: 80).disabled(model.working)
                                .accessibilityIdentifier("inbox_detail.act.open_target")
                        }
                    }.padding(18).background(.white, in: .rect(cornerRadius: 24)).padding(.horizontal, 30).padding(.top, 30)
                    AuthButton(copy: Copy("txt.inbox.ack")) { Task { await model.acknowledge() } }
                        .frame(width: 196).disabled(model.working).accessibilityIdentifier("inbox_detail.act.ack").padding(.top, 63)
                    if let notice = model.notice { CopyText(notice).font(ComponentStyle.rounded(14)).padding(20) }
                }.padding(.top, 90)
            }.scrollIndicators(.hidden)
        }.frame(maxWidth: .infinity, maxHeight: .infinity).accessibilityIdentifier("inbox_detail")
            .task(id: item.value) { await model.checkTarget() }
    }
}

struct InboxPushCard: View {
    @Bindable var push: InboxPushPresentation
    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Image(systemName: "bell.badge.fill").font(.system(size: 23)).foregroundStyle(LinearGradient(colors: [Color(white: 0.34), Color(red: 0.50, green: 0.65, blue: 0.55)], startPoint: .top, endPoint: .bottom)).accessibilityHidden(true)
            CopyText(Copy("txt.inbox.enable_push")).font(ComponentStyle.rounded(14, .semibold)).foregroundStyle(Color(white: 0.56))
                .frame(maxWidth: .infinity, alignment: .leading)
            Button { Task { await push.enable() } } label: {
                CopyText(Copy("txt.inbox.enable_push_button")).font(ComponentStyle.rounded(14, .semibold))
            }.buttonStyle(.glassProminent).tint(.green).buttonBorderShape(.capsule).disabled(push.working)
                .accessibilityIdentifier("inbox.act.enable_push")
        }.padding(.horizontal, 15).padding(.vertical, 9).background(.white, in: .rect(cornerRadius: 15))
    }
}
