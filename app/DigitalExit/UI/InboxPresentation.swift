import Foundation
import Observation
import UIKit

struct InboxItem: Identifiable, Hashable {
    static func == (a: InboxItem, b: InboxItem) -> Bool { a.value == b.value }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
    let value: JSONValue
    var id: String { value["id"].string ?? "" }
    var kind: String { value["kind"].string ?? "" }
    var created: Date { ServerClock.date(value["created_at"]) ?? .distantPast }
    var isPin: Bool { kind.hasPrefix("pin_") }
    var body: String { value["pin_body"].string ?? Copy("txt.pin.deleted_body").text }
    var text: Copy {
        let key: String
        switch kind {
        case "pin_joined": key = "txt.notice.pin_joined"
        case "pin_changed": key = "txt.notice.pin_changed"
        case "pin_deleted": key = "txt.notice.pin_deleted"
        case "pin_ended": key = "txt.notice.pin_ended"
        case "pin_removed": key = "txt.notice.pin_removed"
        case "mention": key = "txt.notice.mention"
        case "report_handled": key = "txt.notice.report_handled"
        default: key = "txt.common.failed"
        }
        let actor = value["actor"]
        let name = actor["withdrawn"].bool ? Copy("txt.common.withdrawn_person").text : actor["name"].string.map { "@" + $0 } ?? ""
        return Copy(key, name)
    }
    var targetAvailable: Bool {
        if isPin { return value["pin_id"].string != nil && value["pin_body"].string != nil }
        return kind == "mention" && value["message_id"].string != nil
    }
}
struct InboxDay: Identifiable {
    let id: Date
    let items: [InboxItem]
}

@MainActor @Observable final class InboxPresentation {
    let signals: SignalState
    var selected: InboxItem?
    var notice: Copy?
    private(set) var working = false
    var images: [StorageImage: UIImage] = [:]
    var fetchImage: (@MainActor (StorageImage) async throws -> Data)?
    private let offline: @MainActor () -> Bool
    private let api: @MainActor (String, [String: JSONValue]) async throws -> JSONValue
    private var hiddenTargets = Set<String>()
    private var checkedTargets = Set<String>()
    init(signals: SignalState, offline: @escaping @MainActor () -> Bool = { false },
         api: @escaping @MainActor (String, [String: JSONValue]) async throws -> JSONValue) {
        self.signals = signals; self.offline = offline; self.api = api
    }
    var items: [InboxItem] {
        (signals.notifications?["items"].list ?? []).map(InboxItem.init).sorted { $0.created > $1.created }
    }
    var load: LoadPresentation<[InboxItem]> {
        guard signals.notifications != nil else {
            return signals.notificationsFailed ? .error(Copy("txt.common.failed")) : .loading
        }
        if signals.offline { return items.isEmpty ? .offlineEmpty(Copy("txt.inbox.empty")) : .offline(items) }
        return items.isEmpty ? .empty(Copy("txt.inbox.empty")) : .ready(items)
    }
    func days(calendar: Calendar = .current) -> [InboxDay] {
        let groups = Dictionary(grouping: items) { calendar.startOfDay(for: $0.created) }
        return groups.keys.sorted(by: >).map { InboxDay(id: $0, items: groups[$0]!) }
    }
    static func heading(_ date: Date, now: Date, calendar: Calendar = .current) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return Copy("txt.inbox.today").text }
        return "\(calendar.component(.month, from: date))/\(calendar.component(.day, from: date))"
    }
    func refresh() async { await signals.refreshNotifications(); await updated() }
    func updated() async {
        if let selected, !working, signals.notifications != nil {
            self.selected = items.first { $0.id == selected.id }
        }
        guard let fetchImage else { return }
        let paths = Set(items.compactMap { $0.value["actor"].storageImage() })
        images = images.filter { paths.contains($0.key) }
        for path in paths where images[path] == nil {
            if let data = try? await fetchImage(path), let image = UIImage(data: data) { images[path] = image }
        }
    }
    func open(_ item: InboxItem) { guard !working else { return }; selected = item; notice = nil }
    func back() { guard !working else { return }; selected = nil; notice = nil }
    var canOpenTarget: Bool { selected.map { $0.targetAvailable && !hiddenTargets.contains($0.id) && (!$0.isPin || checkedTargets.contains($0.id)) } ?? false }
    func checkTarget() async {
        guard let item = selected, item.isPin, item.targetAvailable else { return }
        do {
            _ = try await api("pin_get", ["id": item.value["pin_id"]])
            guard selected?.id == item.id else { return }
            hiddenTargets.remove(item.id); checkedTargets.insert(item.id)
        } catch {
            guard selected?.id == item.id else { return }
            if (error as? APIError)?.word == "not_found" { hiddenTargets.insert(item.id) }
            else { notice = OnboardingPresentation.failure(error, screen: .home) ?? Copy("txt.common.failed") }
        }
    }
    func openTarget(pin: @MainActor (PinRecord) async -> Void, chat: @MainActor () -> Void) async {
        guard !working, canOpenTarget, let item = selected else { return }
        if !item.isPin { selected = nil; chat(); return }
        working = true; defer { working = false }
        do {
            let value = try await api("pin_get", ["id": item.value["pin_id"]])
            let record = PinRecord(value: value)
            guard record.place != nil else { throw ClientFailure.invalidResponse }
            selected = nil; notice = nil; await pin(record)
        } catch {
            if (error as? APIError)?.word == "not_found" { hiddenTargets.insert(item.id) }
            notice = OnboardingPresentation.failure(error, screen: .home) ?? Copy("txt.common.failed")
        }
    }
    func acknowledge() async {
        guard !working, let item = selected else { return }
        guard !offline() else { notice = Copy("txt.common.offline_write"); return }
        working = true; notice = nil
        defer { working = false }
        do {
            let result = try await api("notification_ack", ["id": .string(item.id)])
            guard result["acked"] == .bool(true) else { throw ClientFailure.invalidResponse }
            signals.acknowledgedNotification(item.id); selected = nil
        } catch { notice = OnboardingPresentation.failure(error, screen: .home) ?? Copy("txt.common.failed") }
    }
}

@MainActor @Observable final class InboxPushPresentation {
    enum Permission { case unknown, notDetermined, denied, allowed }
    private(set) var permission: Permission = .unknown
    private(set) var working = false
    var notice: Copy?
    let status: @MainActor () async -> Permission
    let request: @MainActor () async throws -> Bool
    let settings: @MainActor () async -> Void
    let register: @MainActor () -> Void
    init(status: @escaping @MainActor () async -> Permission, request: @escaping @MainActor () async throws -> Bool,
         settings: @escaping @MainActor () async -> Void, register: @escaping @MainActor () -> Void) {
        self.status = status; self.request = request; self.settings = settings; self.register = register
    }
    var showEnable: Bool { permission == .notDetermined || permission == .denied }
    func refresh() async { permission = await status() }
    func enable() async {
        guard !working else { return }; working = true; defer { working = false }
        await refresh()
        do {
            if permission == .notDetermined { _ = try await request(); await refresh(); register() }
            else if permission == .denied { await settings() }
        } catch { notice = Copy("txt.common.failed") }
    }
}
