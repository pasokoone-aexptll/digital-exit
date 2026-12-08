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
    // タブを変えるときは、タブの並び（Home・地図・通知・設定）の向きに画面ごと滑らせる（標準の push の移り方）。
    // 滑っている間だけ、タブのバーを動かさずに上に重ねる。
    @State private var shownTab: MemberTab?
    @State private var slideEdge: Edge = .trailing
    @State private var sliding = false
    private var tab: MemberTab { shownTab ?? selection }
    private var bar: AnyView { AnyView(TabBar(selected: selection, hasNotifications: hasNotifications) { safety?.closeReport(); safety?.closePerson(); selection = $0; safetyPage = nil }) }
    // ブロックとアカウントは、設定の NavigationStack に push する。下のタブのバーは設定のものを使う。
    private func safetyScreen(_ page: String) -> AnyView {
        if page == "blocks", let safety { return AnyView(BlocksScreen(model: safety, back: { safetyPage = nil }, bottomBar: AnyView(EmptyView()))) }
        if page == "account", let account, let settings {
            return AnyView(AccountScreen(model: account, settings: settings, back: { safetyPage = nil }, withdraw: { withdrawal?.beginWithdrawal() }, bottomBar: AnyView(EmptyView())))
        }
        return AnyView(EmptyView())
    }
    var body: some View {
        ZStack {
        Group {
            if let operations, operations.visible, session?.router.account?.isOperator == true {
                OperatorScreens(model: operations)
            } else if let settings, tab == .settings || settingsVisible {
                SettingsScreens(model: settings, isOperator: session?.router.account?.isOperator == true, openOperator: { operations?.open(.op_home) }, openSafety: { safetyPage = $0 }, back: { selection = settings.back(); settingsVisible = false },
                    bottomBar: AnyView(TabBar(selected: selection, hasNotifications: hasNotifications) { selection = $0; settingsVisible = false; settings.open(.settings) }),
                    safetyPage: $safetyPage, safetyContent: { page in safetyScreen(page) })
            } else if tab == .map, let session {
                LiveMapScreen(session: session, selection: $selection, hasNotifications: hasNotifications, pins: pins, replaceImage: {
                    settings?.open(session.router.account?.hiddenImages.contains(.avatar) == true ? .profile_edit : .street_icon); settingsVisible = true
                }).ignoresSafeArea(.container)
            } else if tab == .home, let pins, let session {
                HomeScreen(model: pins, ghost: session.visit?.ghost == true ? .ghost : .public,
                    selectGhost: { value in Task { await session.visit?.selectGhost(value) } },
                    create: { selection = .map; Task { await pins.beginCreate() } },
                    open: { pin in selection = .map; Task { await pins.open(pin) } },
                    invite: { settings?.open(.invite, from: .home); settingsVisible = true },
                    bottomBar: AnyView(TabBar(selected: selection, hasNotifications: hasNotifications) { selection = $0 }))
                    .task { pins.homeVisible = true; session.openedHome(); await pins.refreshHome() }
                    .onDisappear { pins.homeVisible = false }
            } else if tab == .inbox, let session {
                LiveInboxScreen(session: session, pins: pins, selection: $selection)
            } else {
                VStack(spacing: 0) {
                    Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
                    TabBar(selected: selection, hasNotifications: hasNotifications) { selection = $0 }
                }.background(Color.white).ignoresSafeArea(edges: .bottom)
            }
        }.id(tab).transition(.push(from: slideEdge))
        }
        .overlay {
            if sliding {
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    TabBar(selected: selection, hasNotifications: hasNotifications) { _ in }
                }.ignoresSafeArea(edges: .bottom).allowsHitTesting(false)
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
        .onChange(of: selection) { old, new in
            operations?.close(); safetyPage = nil; settingsVisible = false; settings?.open(.settings)
            guard old != new else { return }
            let order = MemberTab.allCases
            slideEdge = (order.firstIndex(of: new) ?? 0) > (order.firstIndex(of: old) ?? 0) ? .trailing : .leading
            sliding = true
            withAnimation(.smooth(duration: 0.35)) { shownTab = new } completion: { sliding = false }
        }
        .onChange(of: session?.signals.revision) { _, _ in Task { await pins?.refreshSignal() } }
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
