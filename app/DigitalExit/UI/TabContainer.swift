import SwiftUI

struct TabContainer: View {
    @Binding var selection: MemberTab
    let hasNotifications: Bool
    var session: AppSession? = nil
    @State private var pins: PinPresentation?
    @State private var settings: SettingsPresentation?
    @State private var settingsVisible = false
    var body: some View {
        Group {
            if let settings, selection == .settings || settingsVisible {
                SettingsScreens(model: settings, isOperator: session?.router.account?.isOperator == true, back: { selection = settings.back(); settingsVisible = false },
                    bottomBar: AnyView(TabBar(selected: selection, hasNotifications: hasNotifications) { selection = $0; settingsVisible = false; settings.open(.settings) }))
            } else if selection == .map, let session {
                LiveMapScreen(session: session, selection: $selection, hasNotifications: hasNotifications, pins: pins, replaceImage: {
                    settings?.open(session.router.account?.hiddenImages.contains(.avatar) == true ? .profile_edit : .street_icon); settingsVisible = true
                }).ignoresSafeArea(.container)
            } else if selection == .home, let pins, let session {
                HomeScreen(model: pins, ghost: session.visit?.ghost == true ? .ghost : .public,
                    selectGhost: { value in Task { await session.visit?.selectGhost(value) } },
                    create: { selection = .map; Task { await pins.beginCreate() } },
                    open: { pin in selection = .map; Task { await pins.open(pin) } },
                    invite: { settings?.open(.invite, from: .home); settingsVisible = true },
                    bottomBar: AnyView(TabBar(selected: selection, hasNotifications: hasNotifications) { selection = $0 }))
                    .task { pins.homeVisible = true; session.openedHome(); await pins.refreshHome() }
                    .onDisappear { pins.homeVisible = false }
            } else if selection == .inbox, let session {
                LiveInboxScreen(session: session, pins: pins, selection: $selection)
            } else {
                VStack(spacing: 0) {
                    Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
                    TabBar(selected: selection, hasNotifications: hasNotifications) { selection = $0 }
                }.background(Color.white).ignoresSafeArea(edges: .bottom)
            }
        }.task(id: session?.visit != nil) {
            if pins == nil, let session, let visit = session.visit {
                let commands = CommandClient(api: visit.api, intent: visit.store, connection: session.connection, clock: visit.serverClock)
                settings = SettingsPresentation(offline: { session.connection.offline }, api: { operation, payload in
                    if await visit.serverClock.needsSynchronization() { try await visit.serverClock.synchronize(using: visit.api, connection: session.connection) }
                    settings?.now = try await visit.serverClock.now()
                    return try await session.api(operation, payload)
                },
                    submit: { payload in
                        if await visit.serverClock.needsSynchronization() { try await visit.serverClock.synchronize(using: visit.api, connection: session.connection) }
                        return try await commands.submit(kind: .inviteCreate, body: payload)
                    }, upload: session.upload, logout: { try await session.logout() })
                settings?.fetchImage = { try await session.mapImage(bucket: $0, path: $1) }
                pins = PinPresentation(offline: { session.connection.offline }, restrictedUntil: { session.router.account?.restrictedUntil }, refreshAccount: { await session.router.refresh() },
                    api: { try await session.api($0, $1) }, submit: { kind, payload in
                        if await visit.serverClock.needsSynchronization() { try await visit.serverClock.synchronize(using: visit.api, connection: session.connection) }
                        return try await commands.submit(kind: kind, body: payload)
                    })
                pins?.fetchImage = { try await session.mapImage(bucket: $0, path: $1) }
            }
        }.onChange(of: selection) { _, _ in settingsVisible = false; settings?.open(.settings) }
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
