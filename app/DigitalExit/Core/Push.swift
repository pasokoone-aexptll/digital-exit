import Foundation
import Observation
import UIKit
import UserNotifications

@MainActor protocol PushDevice: AnyObject {
    func permission(request: Bool) async throws -> Bool
    func register() async throws -> Data
    func cancel()
}

@MainActor final class PhonePushDevice: PushDevice {
    static let shared = PhonePushDevice()
    private var pending: CheckedContinuation<Data, Error>?
    func permission(request: Bool) async throws -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined, request {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        }
        return [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus)
    }
    func register() async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            cancel(); pending = continuation
            UIApplication.shared.registerForRemoteNotifications()
        }
    }
    func finish(_ result: Result<Data, Error>) {
        let continuation = pending; pending = nil
        continuation?.resume(with: result)
    }
    func cancel() { finish(.failure(CancellationError())) }
}

@MainActor @Observable final class PushCoordinator {
    enum Destination { case notifications }
    private(set) var destination: Destination?
    private(set) var refreshNotifications = UUID()
    private(set) var mapToastKey: String?
    var mapVisible = false
    @ObservationIgnored var didTap: (@MainActor () -> Void)?
    private(set) var failed = false
    @ObservationIgnored private let device: any PushDevice
    @ObservationIgnored private let api: any StreetCalling
    @ObservationIgnored private let sleep: @Sendable (TimeInterval) async throws -> Void
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var generation = UUID()
    @ObservationIgnored private var valid = true
    @ObservationIgnored private var permissionRequested = false
    @ObservationIgnored private var pendingHome = false
    init(device: any PushDevice, api: any StreetCalling,
         sleep: @escaping @Sendable (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }) {
        self.device = device; self.api = api; self.sleep = sleep
    }
    static var environment: String {
#if DEBUG
        "development"
#else
        "production"
#endif
    }
    func foreground(homeOpened: Bool) {
        guard valid else { return }
        if homeOpened { pendingHome = true }
        guard work == nil else { return }
        let id = generation
        work = Task { [weak self] in
            guard let self else { return }
            defer {
                if self.generation == id {
                    self.work = nil
                    if self.pendingHome && !self.permissionRequested { self.foreground(homeOpened: true) }
                }
            }
            do {
                let request = homeOpened && !self.permissionRequested
                if request { self.permissionRequested = true }
                let allowed = try await self.device.permission(request: request)
                guard self.valid, self.generation == id else { return }
                if !allowed { try await self.remove(); return }
                // 登録は利用中だけ。初期設定より前に OS が許可済みでも登録しない。
                guard homeOpened else { return }
                let timeout = Task { [weak self, sleep] in
                    do { try await sleep(DeviceRules.pushTimeout); self?.device.cancel() } catch { }
                }
                defer { timeout.cancel() }
                let token = try await self.device.register()
                guard self.valid, self.generation == id else { return }
                let value = try await self.api.call("push_registration", payload: ["action": .string("register"),
                    "environment": .string(Self.environment), "token": .string(token.map { String(format: "%02x", $0) }.joined())])
                guard value["registered"] == .bool(true) else { throw ClientFailure.invalidResponse }
                self.failed = false
            } catch { if self.valid, self.generation == id { self.failed = true } }
        }
    }
    func remove() async throws {
        let value = try await api.call("push_registration", payload: ["action": .string("remove")])
        guard value["registered"] == .bool(false) else { throw ClientFailure.invalidResponse }
    }
    func invalidate() { valid = false; generation = UUID(); work?.cancel(); work = nil; device.cancel() }
    func tapped() { destination = .notifications; refreshNotifications = UUID(); didTap?() }
    func presented(kind: String?) {
        if mapVisible, kind == "pin_changed" { mapToastKey = "txt.map.pin_changed" }
    }
}

@MainActor final class PushDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    static weak var coordinator: PushCoordinator?
    static var pendingTap = false
    nonisolated static var foregroundOptions: UNNotificationPresentationOptions { [.banner, .sound, .badge] }
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        PhonePushDevice.shared.finish(.success(deviceToken))
    }
    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {
        PhonePushDevice.shared.finish(.failure(ClientFailure.offline))
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping @Sendable (UNNotificationPresentationOptions) -> Void) {
        let kind = notification.request.content.body == NSLocalizedString("txt.push.pin_changed", comment: "") ? "pin_changed" : nil
        Task { @MainActor in Self.coordinator?.presented(kind: kind) }
        completionHandler(Self.foregroundOptions)
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping @Sendable () -> Void) {
        Task { @MainActor in
            if let coordinator = Self.coordinator { coordinator.tapped() } else { Self.pendingTap = true }
            completionHandler()
        }
    }
}
