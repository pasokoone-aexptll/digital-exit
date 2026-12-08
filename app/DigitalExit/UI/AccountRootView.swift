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
    @State private var authFlow: AuthPresentation
    init(model: AppSession) {
        self.model = model
        _onboarding = State(initialValue: OnboardingPresentation(router: model.router, connection: model.connection, api: model.api, upload: model.upload, clear: { try await model.auth.clear(); await model.router.refresh() }, logout: { try await model.resumeVisit(); try await model.logout() }))
        let authFlow = AuthPresentation(auth: model.auth, router: model.router, connection: model.connection)
        // 成功の印を見せてから次の画面へ（動画：印が出てから 0.94 秒で左へ抜ける）。
        authFlow.successPause = .milliseconds(1060)
        _authFlow = State(initialValue: authFlow)
    }
    var body: some View {
        Group {
            if !launchCompleted {
                SplashLaunch(ready: model.router.destination != .launch || model.router.stateKey == "st.offline") { launchCompleted = true }
            } else if authFlow.formVisible && authFlow.screen == .review {
                ReviewLoginScreen(model: authFlow)
            } else if authFlow.formVisible || model.router.destination == .welcome {
                // ようこそ・メール・コードは1枚で動く（オーナーの動画）。
                AuthStage(model: authFlow, review: authFlow.chooseReview)
            } else if model.router.destination == .launch {
                LaunchScreen(done: true, offline: model.router.stateKey == "st.offline") {
                    Task { await model.router.refresh(); authFlow.accountUpdated() }
                }
            } else if model.router.destination == .blocked_access {
                BlockedAccessScreen(suspended: model.router.account?.status == .suspended, offline: model.connection.offline,
                    logout: {
                        guard !model.connection.offline else { throw ClientFailure.offline }
                        try await model.resumeVisit()
                        try await model.logout()
                        authFlow.signedOut()
                    }, withdraw: { onboarding.error = nil; declining = true })
            } else if model.router.destination == .home {
                MemberTabsView(signals: model.signals, push: model.push, session: model)
            } else {
                OnboardingScreens(model: onboarding)
            }
        }
        .overlay(alignment: .top) {
            if authFlow.registeredNotice { RegisteredNotice().padding(.horizontal, 35).padding(.top, 60) }
        }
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
