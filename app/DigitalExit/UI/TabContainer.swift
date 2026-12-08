import SwiftUI

struct TabContainer: View {
    @Binding var selection: MemberTab
    let hasNotifications: Bool
    var session: AppSession? = nil
    @State private var operations: OperatorPresentation?
    @State private var pins: PinPresentation?
    @State private var settings: SettingsPresentation?
    @State private var settingsVisible = false
    @State private var safety: SafetyPresentation?
    @State private var account: AccountPresentation?
    @State private var safetyPage: String?
    @State private var withdrawal: OnboardingPresentation?
    @State private var mapModels = LiveMapModels()
    // Home のチケットから招待のページへ：チケットが縦に引き伸ばされながら薄くなり、下からページが現れる。戻るときは逆。
    @State private var ticketFrame: CGRect = .zero
    @State private var ticketShown = false
    @State private var ticketExpanded = false
    @State private var fromTicket = false
    private static let ticketMotion = Animation.smooth(duration: 0.45)
    // タブを変えるときは、タブの並び（Home・地図・通知・設定）の向きに画面だけを滑らせる（標準の push の移り方）。
    // タブのバーは1つだけで、動かさない。地図のときの色へは、ぬるっと変える（オーナーの指示 2026-12-08）。
    @State private var shownTab: MemberTab?
    @State private var slideEdge: Edge = .trailing
    // 今のタブをもう一度押した回数（下の階層から最初の画面へ戻す）。
    @State private var reselect = 0
    private var space: AnyView { AnyView(Color.clear.frame(height: ComponentStyle.tabHeight).allowsHitTesting(false)) }
    private var showsBar: Bool {
        !(operations?.visible == true && session?.router.account?.isOperator == true) && !(tab == .map && pins?.surface == .place)
            // 招待の QR のページではタブのバーを出さない（戻るボタンで戻る。オーナーの指示 2026-12-08）。
            && !((tab == .settings || settingsVisible) && settings?.screen == .invite)
    }
    private func openTicket() {
        guard settings != nil else { return }
        settings?.open(.invite, from: .home)
        fromTicket = true; ticketExpanded = false; ticketShown = true
        withAnimation(Self.ticketMotion) { ticketExpanded = true; settingsVisible = true }
        Task { try? await Task.sleep(for: .seconds(0.5)); if ticketExpanded { ticketShown = false } }
    }
    private func closeTicket() {
        ticketExpanded = true; ticketShown = true
        withAnimation(Self.ticketMotion) { ticketExpanded = false; settingsVisible = false }
        Task { try? await Task.sleep(for: .seconds(0.5)); if !ticketExpanded { ticketShown = false; fromTicket = false } }
    }
    // ほかのタブから設定の下のページ（招待など）を開くときも、右から滑らせる。
    private func openSettingsOver() {
        slideEdge = .trailing
        withAnimation(.smooth(duration: 0.35)) { settingsVisible = true }
    }
    private func select(_ value: MemberTab) {
        safety?.closeReport(); safety?.closePerson()
        if value == selection {
            reselect += 1; safetyPage = nil; settings?.open(.settings)
            if settingsVisible { slideEdge = .leading; withAnimation(.smooth(duration: 0.35)) { settingsVisible = false } }
        } else { selection = value }
    }
    private var tab: MemberTab { shownTab ?? selection }
    private var bar: AnyView { AnyView(TabBar(selected: selection, hasNotifications: hasNotifications) { safety?.closeReport(); safety?.closePerson(); selection = $0; safetyPage = nil }) }
    // ブロックとアカウントは、設定の NavigationStack に push する。下のタブのバーは設定のものを使う。
    private func safetyScreen(_ page: String) -> AnyView {
        if page == "blocks", let safety { return AnyView(BlocksScreen(model: safety, back: { safetyPage = nil }, bottomBar: AnyView(EmptyView()))) }
        if page == "account", let account, let settings {
            return AnyView(AccountScreen(model: account, settings: settings, back: { safetyPage = nil }, withdraw: { withdrawal?.beginWithdrawal() }, bottomBar: AnyView(EmptyView()), inNavigation: true))
        }
        return AnyView(EmptyView())
    }
    var body: some View {
        // 中身（地図など）が安全域の外へ広がっても、外の枠の大きさを変えない（タブのバーが下から出てくるのを防ぐ）。
        GeometryReader { frame in
        ZStack {
        Group {
            if let operations, operations.visible, session?.router.account?.isOperator == true {
                OperatorScreens(model: operations)
            } else if let settings, tab == .settings || settingsVisible {
                SettingsScreens(model: settings, isOperator: session?.router.account?.isOperator == true, openOperator: { operations?.open(.op_home) }, openSafety: { safetyPage = $0 }, back: {
                    let target = settings.back()
                    if fromTicket && target == selection { closeTicket() }
                    else if target == selection { slideEdge = .leading; withAnimation(.smooth(duration: 0.35)) { settingsVisible = false } }
                    else { selection = target; settingsVisible = false }
                },
                    bottomBar: space,
                    safetyPage: $safetyPage, safetyContent: { page in safetyScreen(page) })
            } else if tab == .map, let session {
                LiveMapScreen(session: session, selection: $selection, hasNotifications: hasNotifications, pins: pins, bottomBar: space, replaceImage: {
                    settings?.open(session.router.account?.hiddenImages.contains(.avatar) == true ? .profile_edit : .street_icon); openSettingsOver()
                }, models: mapModels).ignoresSafeArea(.container)
            } else if tab == .home, let pins, let session {
                HomeScreen(model: pins, ghost: session.visit?.ghost == true ? .ghost : .public,
                    selectGhost: { value in Task { await session.visit?.selectGhost(value) } },
                    create: { let ready = pins.prepareCreate(); selection = .map; if ready { Task { await pins.loadCreate() } } },
                    open: { pin in let ready = pins.prepareOpen(pin); selection = .map; if ready { Task { await pins.refreshDetail() } } },
                    invite: openTicket,
                    ticketFrame: { ticketFrame = $0 },
                    bottomBar: space)
                    .task { pins.homeVisible = true; session.openedHome(); await pins.refreshHome() }
                    .onDisappear { pins.homeVisible = false }
            } else if tab == .inbox, let session {
                LiveInboxScreen(session: session, pins: pins, selection: $selection, bottomBar: space, reselect: reselect)
            } else {
                Color.white.ignoresSafeArea()
            }
        }.id(settingsVisible ? "settings-over" : tab.rawValue)
            .transition(fromTicket ? AnyTransition.opacity : AnyTransition.push(from: slideEdge))
        }
            // チケットが引き伸ばされながら薄くなる（押した場所から画面いっぱいへ）。
        .overlay(alignment: .topLeading) {
                if ticketShown, let remaining = pins?.remaining, ticketFrame.width > 0 {
                    let scaleX = frame.size.width / ticketFrame.width
                    let scaleY = (frame.size.height + frame.safeAreaInsets.top + frame.safeAreaInsets.bottom) / ticketFrame.height
                    InviteTicket(remaining: remaining, identified: false)
                        .frame(width: ticketFrame.width, height: ticketFrame.height)
                        .scaleEffect(x: ticketExpanded ? scaleX : 1, y: ticketExpanded ? scaleY : 1, anchor: .center)
                        .position(x: ticketExpanded ? frame.size.width / 2 : ticketFrame.midX - frame.frame(in: .global).minX,
                                  y: ticketExpanded ? (frame.size.height + frame.safeAreaInsets.bottom - frame.safeAreaInsets.top) / 2 : ticketFrame.midY - frame.frame(in: .global).minY)
                        .opacity(ticketExpanded ? 0 : 1)
                        .allowsHitTesting(false)
                }
            }
        .frame(width: frame.size.width, height: frame.size.height)
        // キーボードで外の枠を縮めない（縮めると中の入力欄が作り直され、文字を打てなくなる）。
        }.ignoresSafeArea(.keyboard)
        .overlay {
            // キーボードの後ろでも、画面の下の端に付けたままにする。
            if showsBar {
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    TabBar(selected: selection, hasNotifications: hasNotifications, onSelect: select)
                }.ignoresSafeArea(.all, edges: .bottom).transition(.opacity)
            }
        }.task(id: session?.visit != nil) {
            if pins == nil, let session, let visit = session.visit {
                let commands = CommandClient(api: visit.api, intent: visit.store, connection: session.connection, clock: visit.serverClock)
                operations = OperatorPresentation(allowed: { session.router.account?.isOperator == true }, offline: { session.connection.offline }, api: session.api,
                    submit: { payload in
                        if await visit.serverClock.needsSynchronization() { try await visit.serverClock.synchronize(using: visit.api, connection: session.connection) }
                        return try await commands.submit(kind: .stickerCreate, body: payload)
                    }, writer: { session.stickerWriter }, locate: {
                        let locator = MapLocator(source: PhoneLocationSource())
                        if case .located(let point) = await locator.locate() { return point }; return nil
                    })
                operations?.selfID = await session.auth.current()?.user.uuidString
                operations?.fetchImage = { try await session.mapImage($0) }
                settings = SettingsPresentation(offline: { session.connection.offline }, api: { operation, payload in
                    if await visit.serverClock.needsSynchronization() { try await visit.serverClock.synchronize(using: visit.api, connection: session.connection) }
                    settings?.now = try await visit.serverClock.now()
                    return try await session.api(operation, payload)
                },
                    submit: { payload in
                        if await visit.serverClock.needsSynchronization() { try await visit.serverClock.synchronize(using: visit.api, connection: session.connection) }
                        return try await commands.submit(kind: .inviteCreate, body: payload)
                    }, upload: session.upload, logout: { try await session.logout() })
                account = AccountPresentation(offline: { session.connection.offline }, fetch: { try await session.auth.user() }, change: { try await session.auth.changeEmail($0) }, verify: { try await session.auth.verifyEmailChange(email: $0, code: $1) })
                let userID = await session.auth.current()?.user.uuidString
                safety = SafetyPresentation(offline: { session.connection.offline }, selfID: { userID }, api: session.api)
                safety?.fetchImage = { try await session.mapImage($0) }
                safety?.changed = { await pins?.refreshSignal(); session.signals.refreshVisibleContent() }
                withdrawal = OnboardingPresentation(router: session.router, connection: session.connection, api: session.api, upload: session.upload,
                    clear: { try await session.auth.clear(); await session.router.refresh() }, logout: { try await session.logout() })
                settings?.fetchImage = { try await session.mapImage($0) }
                pins = PinPresentation(offline: { session.connection.offline }, restrictedUntil: { session.router.account?.restrictedUntil }, refreshAccount: { await session.router.refresh() },
                    api: { try await session.api($0, $1) }, submit: { kind, payload in
                        if await visit.serverClock.needsSynchronization() { try await visit.serverClock.synchronize(using: visit.api, connection: session.connection) }
                        return try await commands.submit(kind: kind, body: payload)
                    })
                pins?.fetchImage = { try await session.mapImage($0) }
            }
        }.environment(\.safety, safety)
        .sheet(isPresented: Binding(get: { safety?.personID != nil || safety?.target != nil }, set: { if !$0 { safety?.closeReport(); safety?.closePerson() } })) {
            if let safety {
                Group {
                    if safety.target != nil { ReportScreen(model: safety, bottomBar: bar) }
                    else { PersonScreen(model: safety, bottomBar: bar) }
                }.environment(\.safety, safety).presentationDetents([.large]).presentationDragIndicator(.visible).nonDimmingSheet()
            }
        }
        .fullScreenCover(isPresented: Binding(get: { withdrawal?.withdrawVisible == true }, set: { withdrawal?.withdrawVisible = $0 })) {
            if let withdrawal { WithdrawScreen(model: withdrawal, cancel: { withdrawal.withdrawVisible = false }) }
        }
        // アカウントのページを離れたら、途中のメールアドレスの変更をやめる。
        .onChange(of: safetyPage) { _, page in if page != "account" { account?.cancel() } }
        .onChange(of: selection) { old, new in
            operations?.close(); safetyPage = nil; settingsVisible = false; settings?.open(.settings); fromTicket = false; ticketShown = false
            guard old != new else { return }
            let order = MemberTab.allCases
            slideEdge = (order.firstIndex(of: new) ?? 0) > (order.firstIndex(of: old) ?? 0) ? .trailing : .leading
            withAnimation(.smooth(duration: 0.35)) { shownTab = new }
        }
        .onChange(of: session?.signals.revision) { _, _ in Task { await pins?.refreshSignal() } }
        // 起動して最初のタブの切り替えでも滑らせるため、表示中のタブを最初に決めておく。
        .onAppear { if shownTab == nil { shownTab = selection } }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                if let now = try? await session?.visit?.serverClock.now() {
                    pins?.tick(now); session?.signals.expireNotifications(at: now)
                    if selection == .settings || settingsVisible { await settings?.tick(now) }
                }
            }
        }.preferredColorScheme(selection == .map ? .dark : .light)
    }
}
