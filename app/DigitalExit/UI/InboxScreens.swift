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
        .task { clearBadge(); await model.refresh(); await push.refresh() }
        .onChange(of: session.signals.notificationRevision) { _, _ in clearBadge(); Task { await model.updated() } }
        .onChange(of: session.push?.refreshNotifications) { _, _ in model.back() }
        .onChange(of: phase) { _, value in if value == .active { clearBadge(); Task { await push.refresh() } } }
    }
    // お知らせのタブを開いている間は、アプリのアイコンの数を 0 にする（3 の 2-11、6 の §10）。
    private func clearBadge() {
        guard phase == .active else { return }
        Task { try? await UNUserNotificationCenter.current().setBadgeCount(0) }
    }
}

// 行と行の間を広く、行の中（文・PIN の本文・時刻）を狭くして、1件のまとまりを分かりやすくする（オーナーの指示 2026-12-08）。
enum InboxStyle {
    static let rowSpacing: CGFloat = 30
    static let titleSpacing: CGFloat = 4
    static let timeSpacing: CGFloat = 6
    static let dayGap: CGFloat = 44
}

// 一覧のスクロールの量と、日付の見出しの位置（一覧の中の座標。スクロールでは変わらない）。
// 見出しの小さな部品だけがこれを読むので、スクロールしても一覧全体は描き直さない（カクつかない）。
@MainActor @Observable final class InboxScroll {
    var offset: CGFloat = 0
    var headingTops: [Date: CGFloat] = [:]
}

struct InboxScreen: View {
    @Bindable var model: InboxPresentation
    @Bindable var push: InboxPushPresentation
    var openTarget: () -> Void
    var bottomBar: AnyView
    var now: Date = Date()
    var initialScrollDay: Date? = nil
    @State private var scroll = InboxScroll()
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
    // 見出し（ロゴ・「通知」）の下の端。ここより上へ流れた一覧は、ぼかしの下へ潜る。
    static var headerBottom: CGFloat { TabHeaderStyle.top(safeTop: ComponentStyle.homeButton ? 20 : 0) + TabHeaderStyle.height }
    // 一覧の上の端（前の作りでスクロールが始まっていた所）。日付の見出しはここから上の止まる所へ滑らかに移る。
    static var listTop: CGFloat { headerBottom + 32 }
    // 止まった日付の見出しの置き場（ロゴの右。前と同じ位置）。
    static let pinnedOrigin = CGPoint(x: TabHeaderStyle.side + 147, y: TabHeaderStyle.top(safeTop: ComponentStyle.homeButton ? 20 : 0) + 4)
    private var header: some View {
        // 見出しは地図・Home と同じ置き方（TabHeaderStyle）。「通知」の吹き出しはロゴの右下に重ねる（mock 7/通知）。
        ZStack(alignment: .topLeading) {
            DenshinLogo()
            CurvedBubble {
                CopyText(Copy("txt.inbox.title")).font(ComponentStyle.rounded(16, .semibold)).foregroundStyle(Color.green)
            }.fixedSize().accessibilityIdentifier("inbox.title").offset(x: 53, y: 17)
        }.frame(maxWidth: .infinity, alignment: .topLeading).tabHeaderPlacement(safeTop: ComponentStyle.homeButton ? 20 : 0)
    }
    @ViewBuilder private var topNotices: some View {
        if push.showEnable {
            InboxPushCard(push: push).padding(.horizontal, 25)
        }
        if !push.showEnable, !model.items.isEmpty { Color.clear.frame(height: 48) }
        if let notice = push.notice { CopyText(notice) }
        if model.load.stateKey == "st.offline" {
            Toast(copy: Copy("txt.common.offline_read"), retry: { Task { await model.refresh() } }, light: true).padding(.horizontal, 25)
        }
    }
    private var list: some View {
        Group {
            if model.items.isEmpty {
                VStack(spacing: 0) {
                    header.padding(.bottom, 32)
                    topNotices
                    emptyContent
                }
            } else {
                ZStack(alignment: .topLeading) {
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 0) {
                                VStack(spacing: 0) { topNotices }.padding(.horizontal, -26).padding(.bottom, 12)
                                ForEach(model.days()) { day in
                                    Section {
                                        ForEach(day.items) { item in
                                            InboxRow(item: item, image: item.value["actor"].storageImage().flatMap { model.images[$0] }, now: now) { model.open(item) }
                                                .padding(.bottom, InboxStyle.rowSpacing)
                                                .riseIn(model.items.firstIndex(where: { $0.id == item.id }) ?? 0)
                                        }
                                        Color.clear.frame(height: InboxStyle.dayGap - InboxStyle.rowSpacing)
                                    } header: {
                                        InboxListHeading(scroll: scroll, day: day.id) { dayHeading(day.id) }
                                            .frame(height: 36, alignment: .topLeading).padding(.bottom, 8)
                                            .id(day.id)
                                            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("inboxContent")).minY } action: { scroll.headingTops[day.id] = $0 }
                                    }
                                }
                            }.padding(.horizontal, 26).padding(.top, Self.listTop).padding(.bottom, initialScrollDay == nil ? 16 : 852)
                                .coordinateSpace(.named("inboxContent"))
                        }.scrollIndicators(.hidden)
                            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, value in scroll.offset = value }
                            .onChange(of: model.items, initial: true) { _, _ in
                                if let initialScrollDay { Task { @MainActor in
                                    await Task.yield(); proxy.scrollTo(initialScrollDay, anchor: .top)
                                } }
                            }
                    }
                    // 上の端：一覧は見出しの後ろへ潜り、ロゴのすぐ下からぼかしで消えていく（Home・設定と同じ部品）。
                    TopBlurBand(solid: Self.headerBottom - TabHeaderStyle.height / 2)
                    header
                    InboxPinnedHeading(scroll: scroll, now: now) { dayHeading($0) }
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
// 日付の見出しは、設定の名前と同じく、スクロールの量に合わせて一覧の中の場所から上の止まる所（ロゴの右）へ滑らかに移る。
// 新しい日付が上がってくる間、前に止まっていた日付は薄くなって消える（オーナーの指示 2026-12-08）。
@MainActor enum InboxHeadingMotion {
    // 一覧の中での y（スクロールで動く）。
    static func screenY(_ top: CGFloat, scroll: InboxScroll) -> CGFloat { top - scroll.offset }
    static func progress(_ top: CGFloat, scroll: InboxScroll) -> CGFloat {
        let start = InboxScreen.listTop, end = InboxScreen.pinnedOrigin.y
        return min(max((start - screenY(top, scroll: scroll)) / (start - end), 0), 1)
    }
    // 上へ流れ始めた見出しのうち、いちばん下のもの（今の日付）と、その1つ上（前に止まっていた日付）。
    static func passed(_ scroll: InboxScroll) -> (current: (Date, CGFloat)?, previous: (Date, CGFloat)?) {
        let list = scroll.headingTops.filter { screenY($0.value, scroll: scroll) <= InboxScreen.listTop }.sorted { $0.value > $1.value }
        return (list.first.map { ($0.key, $0.value) }, list.dropFirst().first.map { ($0.key, $0.value) })
    }
}
private struct InboxListHeading<Content: View>: View {
    let scroll: InboxScroll
    let day: Date
    @ViewBuilder var content: () -> Content
    var body: some View {
        let top = scroll.headingTops[day] ?? .infinity
        // 上へ流れ始めたら、一覧の中の見出しは隠し、上に重ねた見出しが動きを引き継ぐ。
        content().opacity(top.isFinite && InboxHeadingMotion.screenY(top, scroll: scroll) <= InboxScreen.listTop ? 0 : 1)
    }
}
private struct InboxPinnedHeading<Content: View>: View {
    let scroll: InboxScroll
    let now: Date
    @ViewBuilder var content: (Date) -> Content
    var body: some View {
        let passed = InboxHeadingMotion.passed(scroll)
        ZStack(alignment: .topLeading) {
            if let (day, top) = passed.current {
                let move = InboxHeadingMotion.progress(top, scroll: scroll)
                if let (previous, _) = passed.previous {
                    content(previous).offset(x: InboxScreen.pinnedOrigin.x, y: InboxScreen.pinnedOrigin.y).opacity(1 - move)
                }
                content(day)
                    .offset(x: 26 + (InboxScreen.pinnedOrigin.x - 26) * move,
                            y: max(InboxScreen.pinnedOrigin.y, InboxHeadingMotion.screenY(top, scroll: scroll)))
            }
        }.allowsHitTesting(false)
    }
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
        }.buttonStyle(PressFeedback(scale: 1.06)).accessibilityIdentifier("inbox.items.row.act.open")
    }
}
struct InboxDetail: View {
    @Bindable var model: InboxPresentation
    let item: InboxItem
    let openTarget: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: model.back) { Image(systemName: "chevron.left").font(.system(size: 22)).frame(width: 34, height: 34) }
                .glassButton().buttonBorderShape(.circle).foregroundStyle(.black).disabled(model.working)
                .accessibilityLabel(Copy("txt.common.back").text).accessibilityIdentifier("inbox_detail.act.back")
                .padding(.leading, 23).padding(.top, ComponentStyle.screenTop)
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
            }.glassButton(prominent: true).tint(.green).buttonBorderShape(.capsule).disabled(push.working)
                .accessibilityIdentifier("inbox.act.enable_push")
        }.padding(.horizontal, 15).padding(.vertical, 9).background(.white, in: .rect(cornerRadius: 15))
    }
}
