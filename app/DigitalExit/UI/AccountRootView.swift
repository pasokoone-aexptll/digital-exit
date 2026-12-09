import SwiftUI

struct AppRootView: View {
    @State private var model: AppSession?
    @State private var failed = false
    var body: some View {
        Group {
            if let model { AccountRootView(model: model) }
            else if failed { CopyText(Copy("txt.common.failed")) }
            else { LaunchScreen(retry: {}) }
        }.task {
            guard model == nil else { return }
            do { model = try AppSession() } catch { failed = true }
        }
    }
}

struct AccountRootView: View {
    @Bindable var model: AppSession
    @Environment(\.scenePhase) private var phase
    @State private var declining = false
    @State private var onboarding: OnboardingPresentation
    @State private var launchCompleted = false
    // 起動の演出のあと、すぐタブに入るときだけ、タブは下から上へ入る（オーナーの指示 2026-12-09）。
    @State private var homeFromSplash = false
    private var homeTransition: AnyTransition {
        homeFromSplash ? .asymmetric(insertion: .move(edge: .bottom), removal: .move(edge: .leading)) : Self.slide
    }
    @State private var authFlow: AuthPresentation
    init(model: AppSession) {
        self.model = model
        _onboarding = State(initialValue: OnboardingPresentation(router: model.router, connection: model.connection, api: model.api, upload: model.upload, clear: { try await model.auth.clear(); await model.router.refresh() }, logout: { try await model.resumeVisit(); try await model.logout() }))
        let authFlow = AuthPresentation(auth: model.auth, router: model.router, connection: model.connection)
        // 成功の印を見せてから次の画面へ（動画：印が出てから 0.94 秒で左へ抜ける）。
        authFlow.successPause = .milliseconds(1060)
        _authFlow = State(initialValue: authFlow)
    }
    static let slide = AnyTransition.asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading))
    static let slideMotion = Animation.smooth(duration: 0.45)
    // どの枠の画面か（枠の中の切り替えは、それぞれの画面が動かす）。
    private var rootKey: String {
        if authFlow.formVisible && authFlow.screen == .review { return "review" }
        if authFlow.formVisible || model.router.destination == .welcome { return "auth" }
        switch model.router.destination {
        case .launch: return "launch"
        case .blocked_access: return "blocked"
        case .home: return "home"
        default: return "onboarding"
        }
    }
    var body: some View {
        Group {
            if !launchCompleted {
                SplashLaunch(ready: model.router.destination != .launch || model.router.stateKey == "st.offline") { homeFromSplash = rootKey == "home"; launchCompleted = true }
            } else if authFlow.formVisible && authFlow.screen == .review {
                ReviewLoginScreen(model: authFlow).transition(Self.slide)
            } else if authFlow.formVisible || model.router.destination == .welcome {
                // ようこそ・メール・コードは1枚で動く（オーナーの動画）。
                AuthStage(model: authFlow, review: authFlow.chooseReview).transition(Self.slide)
            } else if model.router.destination == .launch {
                LaunchScreen(done: true, offline: model.router.stateKey == "st.offline") {
                    Task { await model.router.refresh(); authFlow.accountUpdated() }
                }.transition(.opacity)
            } else if model.router.destination == .blocked_access {
                BlockedAccessScreen(suspended: model.router.account?.status == .suspended, offline: model.connection.offline,
                    logout: {
                        guard !model.connection.offline else { throw ClientFailure.offline }
                        try await model.resumeVisit()
                        try await model.logout()
                        authFlow.signedOut()
                    }, withdraw: { onboarding.error = nil; declining = true }).transition(Self.slide)
            } else if model.router.destination == .home {
                MemberTabsView(signals: model.signals, push: model.push, session: model).transition(homeTransition)
            } else {
                OnboardingScreens(model: onboarding).transition(Self.slide)
            }
        }
        // 画面が替わるときは、右から入り、前の画面は左へ抜ける（オーナーの指示 2026-12-09）。
        .animation(Self.slideMotion, value: launchCompleted ? rootKey : "splash")
        .overlay(alignment: .top) {
            if authFlow.registeredNotice { RegisteredNotice().padding(.horizontal, 35).padding(.top, 60) }
        }
        .onChange(of: rootKey) { _, next in if next != "home" { homeFromSplash = false } }
        .onChange(of: model.router.account) { _, _ in authFlow.accountUpdated() }
        .onChange(of: model.router.destination) { _, next in
            declining = false
            if next == .welcome && !authFlow.busy && !authFlow.awaitingAccount { authFlow.signedOut() }
        }
        .task { await model.router.start(); try? await model.resumeVisit() }
        .task(id: model.router.destination) {
            onboarding.resetScreen()
            if model.router.destination == .home { try? await model.resumeVisit() }
            await model.notificationsForeground(phase == .active)
            if model.router.destination == .welcome_done { await onboarding.loadProfile() }
            if model.router.destination == .consent {
                await onboarding.loadPolicy()
            }
        }
        .onChange(of: phase) { _, next in
            Task {
                if next == .active { await model.router.foreground(); try? await model.resumeVisit() }
                await model.notificationsForeground(next == .active)
            }
        }
        .onChange(of: model.connection.offline) { previous, next in
            if previous && !next { Task { try? await model.resumeVisit() } }
        }
        .fullScreenCover(isPresented: $declining) {
            WithdrawScreen(model: onboarding, cancel: { declining = false })
        }
    }
}
