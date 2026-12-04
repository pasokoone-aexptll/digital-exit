import SwiftUI
import Observation

// spec/03 §1-2・§1-8、spec/04 §14。
enum OperatorRules {
    static let nameMaximum = 30
    static let wordMaximum = 30
    static let wordsMaximum = 1000
    static let inviteMaximum = 1000
    static let versionMaximum = 100
    static let pageSize = 100
    static let areaMinimum = 3
}

@MainActor @Observable final class OperatorPresentation {
    enum Screen: String, CaseIterable {
        case op_home, op_members, op_member, op_reports, op_report, op_invites, op_stickers, op_sticker_new, op_place, op_sticker, op_filter, op_policy
    }
    struct Confirmation {
        let operation: String
        let payload: [String: JSONValue]
        let copy: Copy
        let action: Copy
        let destructive: Bool
    }
    var screen: Screen = .op_home
    var visible = false
    var load: LoadPresentation<JSONValue> = .loading
    var rows: [JSONValue] = []
    var selected: JSONValue = .null
    var query = ""
    var reportState = "open"
    var name = ""
    var newVersion = ""
    var word = ""
    var words: [String] = []
    var originalWords: [String] = []
    var weeklyLimit = 0
    var paused = false
    var until = Date()
    var clearRestriction = false
    var editing: String?
    var busy = false
    var hasMore = false
    var message: Copy?
    var confirmation: Confirmation?
    var selectedIDs: Set<String> = []
    var previewIDs: Set<String>?
    var street: JSONValue?
    var preview: JSONValue?
    var place: GeoCoordinate?
    var candidate: GeoCoordinate?
    var placeCenter: GeoCoordinate?
    var placeOrigin: Screen = .op_sticker_new
    var images: [StorageImage: UIImage] = [:]
    @ObservationIgnored var fetchImage: (StorageImage) async throws -> Data = { _ in throw ClientFailure.invalidResponse }
    @ObservationIgnored var selfID: String?
    @ObservationIgnored let allowed: () -> Bool
    @ObservationIgnored let offline: () -> Bool
    @ObservationIgnored let api: (String, [String: JSONValue]) async throws -> JSONValue
    @ObservationIgnored let submit: ([String: JSONValue]) async throws -> JSONValue
    @ObservationIgnored let writer: () -> StickerWriter?
    @ObservationIgnored let locate: () async -> GeoCoordinate?
    @ObservationIgnored private var generation = UUID()
    @ObservationIgnored private var fetching = false
    init(allowed: @escaping () -> Bool, offline: @escaping () -> Bool,
         api: @escaping (String, [String: JSONValue]) async throws -> JSONValue,
         submit: @escaping ([String: JSONValue]) async throws -> JSONValue,
         writer: @escaping () -> StickerWriter?, locate: @escaping () async -> GeoCoordinate? = { nil }) {
        self.allowed = allowed; self.offline = offline; self.api = api; self.submit = submit; self.writer = writer; self.locate = locate
    }
    var canSend: Bool { allowed() && !busy }
    var area: StreetArea? { street.flatMap { try? StreetArea(response: $0) } }
    var state: String { selected["state"].string ?? "" }
    static func stickerCopy(_ value: String) -> Copy {
        switch value {
        case "registered": Copy("txt.op.sticker_state_registered")
        case "verified_locked": Copy("txt.op.sticker_state_verified_locked")
        case "installed": Copy("txt.op.sticker_state_installed")
        case "published": Copy("txt.op.sticker_state_published")
        case "suspended": Copy("txt.op.sticker_state_suspended")
        case "replaced": Copy("txt.op.sticker_state_replaced")
        default: Copy("txt.common.failed")
        }
    }
    static func memberCopy(_ value: String) -> Copy {
        switch value {
        case "active": Copy("txt.op.member_status_active")
        case "suspended": Copy("txt.op.member_status_suspended")
        case "restricted": Copy("txt.op.member_status_restricted")
        default: Copy("txt.common.failed")
        }
    }
    static func inviteCopy(_ value: String) -> Copy {
        switch value {
        case "usable": Copy("txt.op.invite_state_usable")
        case "used": Copy("txt.op.invite_state_used")
        case "expired": Copy("txt.op.invite_state_expired")
        case "revoked": Copy("txt.op.invite_state_revoked")
        default: Copy("txt.common.failed")
        }
    }
    static func kindCopy(_ value: String) -> Copy {
        switch value {
        case "message": Copy("txt.op.report_kind_message")
        case "pin": Copy("txt.op.report_kind_pin")
        case "avatar": Copy("txt.op.report_kind_avatar")
        case "street_icon": Copy("txt.op.report_kind_street_icon")
        default: Copy("txt.common.failed")
        }
    }
    static func reasonCopy(_ value: String) -> Copy {
        switch value {
        case "spam": Copy("txt.report.reason_spam")
        case "harassment": Copy("txt.report.reason_harassment")
        case "other": Copy("txt.report.reason_other")
        default: Copy("txt.common.failed")
        }
    }
    var title: Copy {
        switch screen {
        case .op_home: Copy("txt.op.home_title")
        case .op_members, .op_member: Copy("txt.op.members_title")
        case .op_reports, .op_report: Copy("txt.op.reports_title")
        case .op_invites: Copy("txt.op.invites_title")
        case .op_stickers, .op_sticker: Copy("txt.op.stickers_title")
        case .op_sticker_new: Copy("txt.op.sticker_new_title")
        case .op_place: Copy("txt.op.sticker_place")
        case .op_filter: Copy("txt.op.filter_title")
        case .op_policy: Copy("txt.op.policy_title")
        }
    }
    var stickerActions: Set<String> {
        switch state {
        case "registered": ["write", "move", "replace", "suspend"]
        case "verified_locked": ["installed", "move", "replace", "suspend"]
        case "installed", "published": ["move", "replace", "suspend"]
        case "suspended": ["replace"]
        default: []
        }
    }
    var reportActions: Set<String> {
        guard selected["state"].string == "open" else { return [] }
        var result: Set<String> = ["resolve_handled", "resolve_no_action"]
        switch selected["target_kind"].string {
        case "message": result.insert("delete_message")
        case "pin": result.insert("delete_pin")
        case "avatar", "street_icon": result.insert("hide_image")
        default: break
        }
        return result
    }
    var canSuspendMember: Bool { canSend && selected["person"]["id"].string?.lowercased() != selfID?.lowercased() }
    var canPreviewArea: Bool {
        guard canSend, selectedIDs.count >= OperatorRules.areaMinimum else { return false }
        let points = rows.filter { Self.selectable($0) && selectedIDs.contains($0["id"].string ?? "") }.compactMap { $0["place"].coordinate }
        guard points.count == selectedIDs.count, let first = points.first,
              let second = points.first(where: { $0 != first }) else { return false }
        return points.contains { point in
            (second.latitude - first.latitude) * (point.longitude - first.longitude) !=
            (second.longitude - first.longitude) * (point.latitude - first.latitude)
        }
    }
    func open(_ target: Screen, row: JSONValue = .null) {
        guard allowed(), !busy else { return }
        generation = UUID(); fetching = false; visible = true; screen = target; selected = row
        load = .loading; rows = []; message = nil; confirmation = nil; editing = nil; hasMore = false
        place = nil; preview = nil; previewIDs = nil
        if target == .op_sticker_new { name = "" }
        if target == .op_member {
            weeklyLimit = Int(row["weekly_limit"].number ?? 0); paused = row["invite_paused"].bool
            until = ServerClock.date(row["restricted_until"]) ?? Date(); clearRestriction = false
            load = .ready(row)
        }
        if [.op_home, .op_sticker_new, .op_place].contains(target) { load = .ready(.null) }
    }
    func close() { generation = UUID(); visible = false; confirmation = nil; rows = []; selected = .null; images = [:] }
    func back() {
        guard !busy else { return }
        if screen == .op_place { finishPlace(save: false); return }
        switch screen {
        case .op_home: close()
        case .op_member: open(.op_members)
        case .op_report: open(.op_reports)
        case .op_sticker, .op_sticker_new: open(.op_stickers)
        default: open(.op_home)
        }
    }
    private func read(_ operation: String, _ payload: [String: JSONValue] = [:]) async throws -> JSONValue {
        guard allowed() else { throw APIError("operator_required") }
        return try await api(operation, payload)
    }
    func refresh(more: Bool = false) async {
        guard allowed(), !fetching else { return }
        fetching = true
        let revision = generation, target = screen
        defer { if revision == generation { fetching = false } }
        do {
            var payload: [String: JSONValue] = [:]
            var operation: String
            switch target {
            case .op_members: operation = "op_members"; payload["query"] = .string(query)
            case .op_reports: operation = "op_reports"; payload["state"] = .string(reportState)
            case .op_invites: operation = "op_invites"
            case .op_report: operation = "op_report_get"; payload["id"] = selected["id"]
            case .op_stickers, .op_sticker: operation = "op_stickers"
            case .op_filter: operation = "op_filter_words"
            case .op_policy: operation = "policy_get"
            default: return
            }
            if more, let last = rows.last, hasMore {
                payload[target == .op_invites ? "before" : "after"] = .object(["created_at": last["created_at"], "id": target == .op_members ? last["person"]["id"] : last["id"]])
            } else if more { return }
            let value = try await read(operation, payload)
            guard revision == generation, allowed() else { return }
            let key = target == .op_members ? "members" : target == .op_reports ? "reports" : target == .op_invites ? "invites" : "stickers"
            if [.op_members, .op_reports, .op_invites, .op_stickers].contains(target) {
                let page = value[key].list
                rows = more ? rows + page : page
                hasMore = target == .op_reports ? value["has_more"].bool : [.op_members, .op_invites].contains(target) && page.count == OperatorRules.pageSize
                load = rows.isEmpty ? .empty(Copy(target.rawValue + ".st.empty")) : .ready(value)
                if target == .op_stickers {
                    if !more { selectedIDs = Set(rows.filter { $0["state"].string == "published" }.compactMap { $0["id"].string }); preview = nil; previewIDs = nil }
                    let current = try await read("street_get")
                    guard revision == generation else { return }; street = current
                }
            } else {
                load = .ready(value)
                if target == .op_report { selected = value }
                if target == .op_sticker {
                    guard let found = value["stickers"].list.first(where: { $0["id"] == selected["id"] }) else { throw APIError("not_found") }
                    selected = found
                }
                if target == .op_filter {
                    originalWords = value["words"].list.compactMap(\.string); words = originalWords
                    if words.isEmpty { load = .empty(Copy("op_filter.st.empty")) }
                }
            }
            for row in rows { await image(row["person"].storageImage(), revision: revision) }
            if target == .op_report { await image(selected["evidence"].storageImage("", bucket: selected["evidence"]["bucket"].string ?? ""), revision: revision) }
        } catch { if revision == generation { load.failed() } }
    }
    private func image(_ path: StorageImage?, revision: UUID) async {
        guard let path, !path.bucket.isEmpty, images[path] == nil else { return }
        if let data = try? await fetchImage(path), revision == generation { images[path] = UIImage(data: data) }
    }
    func search() async { generation = UUID(); fetching = false; rows = []; load = .loading; await refresh() }
    func changeFilter(_ state: String) async { reportState = state; await search() }
    func select(_ row: JSONValue, enabled: Bool) {
        guard Self.selectable(row), let id = row["id"].string else { return }
        if enabled { selectedIDs.insert(id) } else { selectedIDs.remove(id) }
        preview = nil; previewIDs = nil
    }
    static func selectable(_ row: JSONValue) -> Bool { ["installed", "published"].contains(row["state"].string ?? "") }
    func previewArea() async {
        guard allowed(), !busy else { return }
        busy = true; message = nil; let ids = selectedIDs
        defer { busy = false }
        do { let value = try await read("op_area_preview", ["ids": .array(ids.sorted().map(JSONValue.string))]); preview = value; previewIDs = ids }
        catch { message = OnboardingPresentation.failure(error, screen: .home) }
    }
    func ask(_ operation: String, payload: [String: JSONValue], key: String, action: String, destructive: Bool) {
        guard canSend else { return }
        confirmation = Confirmation(operation: operation, payload: payload, copy: Copy(key), action: Copy(action), destructive: destructive)
    }
    func askSuspend() { guard canSuspendMember else { return }; ask("op_member_suspend", payload: ["id": selected["person"]["id"], "suspended": .bool(selected["status"].string != "suspended")], key: selected["status"].string == "suspended" ? "txt.op.unsuspend_confirm" : "txt.op.suspend_confirm", action: selected["status"].string == "suspended" ? "txt.op.unsuspend" : "txt.op.suspend", destructive: selected["status"].string != "suspended") }
    func askSticker(_ replace: Bool) { ask(replace ? "op_sticker_replace" : "op_sticker_suspend", payload: ["id": selected["id"]], key: replace ? "txt.op.sticker_replace_confirm" : "txt.op.sticker_suspend_confirm", action: replace ? "txt.op.sticker_replace" : "txt.op.sticker_suspend", destructive: true) }
    func askStickerDelete() { ask("op_sticker_delete", payload: ["id": selected["id"]], key: "txt.op.sticker_delete_confirm", action: "txt.op.sticker_delete", destructive: true) }
    func askPublish() {
        guard preview != nil, previewIDs == selectedIDs else { return }
        ask("op_area_publish", payload: ["ids": .array(selectedIDs.sorted().map(JSONValue.string))], key: "txt.op.area_publish_confirm", action: "txt.op.area_publish", destructive: true)
    }
    func askPolicy() { guard !newVersion.isEmpty, newVersion.unicodeScalars.count <= OperatorRules.versionMaximum else { return }; ask("op_policy_raise", payload: ["version": .string(newVersion)], key: "txt.op.policy_raise_confirm", action: "txt.op.policy_raise", destructive: true) }
    func cancelConfirm() { confirmation = nil }
    func confirm() async {
        guard let value = confirmation else { return }; confirmation = nil
        await confirm(value)
    }
    // alert の表示時に捕捉した内容を使う。閉じる Binding が先に nil にしても失わない。
    func confirm(_ value: Confirmation) async {
        confirmation = nil
        await mutate(value.operation, payload: value.payload)
    }
    func mutate(_ operation: String, payload: [String: JSONValue]) async {
        guard allowed(), !busy else { return }
        let body = payload.filter { $0.key != "reason" }
        guard !offline() else { message = Copy("txt.common.offline_write"); return }
        busy = true; message = nil; let revision = generation
        defer { busy = false }
        do {
            let value = operation == "sticker_create" ? try await submit(body) : try await read(operation, body)
            guard revision == generation, allowed() else { return }
            message = Copy("txt.common.saved"); editing = nil
            switch operation {
            case "op_sticker_delete":
                busy = false; open(.op_stickers); await refresh()
            case "sticker_create", "op_sticker_replace":
                busy = false; open(.op_sticker, row: value); await refresh()
            case "op_sticker_step", "op_sticker_move", "op_sticker_suspend": selected = value; place = nil; await refresh()
            case "op_member_suspend", "op_member_restrict", "op_invite_policy":
                // 名前の先頭検索でも同名以外を選ばない。全ページから対象IDを照合する。
                var after: JSONValue?; var found: JSONValue?
                repeat {
                    var arguments: [String: JSONValue] = ["query": selected["person"]["name"]]
                    arguments["after"] = after
                    let page = try await read("op_members", arguments)["members"].list
                    found = page.first { $0["person"]["id"] == selected["person"]["id"] }
                    after = page.count == OperatorRules.pageSize ? page.last.map { .object(["created_at": $0["created_at"], "id": $0["person"]["id"]]) } : nil
                } while found == nil && after != nil
                guard let found else { throw APIError("not_found") }; selected = found; load = .ready(found)
            case "op_policy_raise": load = .ready(value)
            case "op_filter_words_set": originalWords = value["words"].list.compactMap(\.string); words = originalWords; word = ""; await refresh()
            default: await refresh()
            }
        } catch { if revision == generation { message = OnboardingPresentation.failure(error, screen: .home) } }
    }
    func restrict() async {
        let date = Date(timeIntervalSince1970: floor(until.timeIntervalSince1970 / 60) * 60)
        let formatter = ISO8601DateFormatter(); formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        await mutate("op_member_restrict", payload: ["id": selected["person"]["id"], "until": clearRestriction ? .null : .string(formatter.string(from: date))])
    }
    func invitePolicy() async { await mutate("op_invite_policy", payload: ["id": selected["person"]["id"], "weekly_limit": .number(Double(weeklyLimit)), "paused": .bool(paused)]) }
    func report(_ operation: String, resolution: String? = nil) async {
        var payload = [resolution == nil ? "report_id" : "id": selected["id"]]
        if let resolution { payload["resolution"] = .string(resolution) }
        await mutate(operation, payload: payload)
    }
    func addWord() {
        guard !word.isEmpty else { return }
        if !words.contains(word) { words.append(word) }; word = ""
    }
    func saveWords() async {
        addWord()
        await mutate("op_filter_words_set", payload: ["add": .array(words.filter { !originalWords.contains($0) }.map(JSONValue.string)), "remove": .array(originalWords.filter { !words.contains($0) }.map(JSONValue.string))])
    }
    func beginPlace() async {
        guard allowed(), !busy else { return }
        placeOrigin = screen; candidate = place ?? selected["place"].coordinate; screen = .op_place
        await loadPlace()
    }
    func loadPlace() async {
        guard allowed() else { return }
        message = nil
        if let street { load = .ready(street) } else { load = .loading }
        let revision = generation
        do {
            let value = try await read("street_get")
            guard revision == generation, screen == .op_place else { return }
            street = value; load = .ready(value)
            if let area { placeCenter = area.reviewCoordinate } else { placeCenter = await locate() }
        } catch {
            guard revision == generation, screen == .op_place else { return }
            load.failed(); message = Copy(street == nil ? "txt.common.failed" : "txt.common.offline_read")
        }
    }
    func finishPlace(save: Bool) { if save { guard let candidate else { return }; place = candidate }; candidate = nil; screen = placeOrigin }
    func savePlace() async {
        guard let place else { return }
        let coordinate = JSONValue.object(["lat": .number(place.latitude), "lon": .number(place.longitude)])
        if screen == .op_sticker_new { await mutate("sticker_create", payload: ["name": .string(name), "place": coordinate]) }
        else { await mutate("op_sticker_move", payload: ["id": selected["id"], "place": coordinate]) }
    }
    static func dateTime(_ value: JSONValue) -> String {
        guard let date = ServerClock.date(value) else { return "" }
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "ja_JP"); formatter.timeZone = TimeZone(identifier: "Asia/Tokyo")
        formatter.dateFormat = Calendar.current.component(.year, from: date) == Calendar.current.component(.year, from: Date()) ? "M/d HH:mm" : "yyyy/M/d HH:mm"
        return formatter.string(from: date)
    }
    func write() async {
        guard allowed(), !busy, state == "registered" else { return }
        guard !offline() else { message = Copy("txt.common.offline_write"); return }
        guard let writer = writer() else { return }
        do {
            let row = try OperatorSticker(selected)
            busy = true; defer { busy = false }
            await writer.write(row)
            message = writer.messageKey.map { Copy($0) }
            if writer.messageKey == "txt.op.write_done" { await refresh() }
        } catch { message = Copy("txt.common.failed") }
    }
}
