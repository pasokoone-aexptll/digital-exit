import SwiftUI
import Observation

enum InviteRules { static let windowDays = 7 }

@MainActor @Observable final class SettingsPresentation {
    enum Screen: String { case settings, profile_edit, street_icon, invite }
    var screen: Screen = .settings
    var origin: MemberTab = .settings
    var profile: LoadPresentation<JSONValue> = .loading
    var icon: LoadPresentation<JSONValue> = .loading
    var invites: LoadPresentation<JSONValue> = .loading
    var policy: JSONValue?
    var name = ""
    var photo: Data?
    var busy = false
    var message: Copy?
    var result: String?
    var confirmingLogout = false
    var revokeID: String?
    var images: [String: UIImage] = [:]
    var now = Date()
    @ObservationIgnored var fetchImage: (String, String) async throws -> Data = { _, _ in throw ClientFailure.invalidResponse }
    @ObservationIgnored let offline: () -> Bool
    @ObservationIgnored let api: (String, [String: JSONValue]) async throws -> JSONValue
    @ObservationIgnored let submit: ([String: JSONValue]) async throws -> JSONValue
    @ObservationIgnored let upload: (Data, Bool) async throws -> Void
    @ObservationIgnored let logout: () async throws -> Void
    @ObservationIgnored private var revision = UUID()
    @ObservationIgnored private var loading = false
    init(offline: @escaping () -> Bool, api: @escaping (String, [String: JSONValue]) async throws -> JSONValue,
         submit: @escaping ([String: JSONValue]) async throws -> JSONValue,
         upload: @escaping (Data, Bool) async throws -> Void, logout: @escaping () async throws -> Void) {
        self.offline = offline; self.api = api; self.submit = submit; self.upload = upload; self.logout = logout
    }
    var load: LoadPresentation<JSONValue> {
        switch screen { case .settings, .profile_edit: return profile; case .street_icon: return icon; case .invite:
            if invites.stateKey == "st.ready", current == nil, history.isEmpty { return .empty(Copy("txt.invite.history_empty")) }
            return invites
        }
    }
    func tick(_ date: Date) async {
        let old = now; now = date
        if screen == .invite, let expiry = invites.value.flatMap({ ServerClock.date($0["current"]["expires_at"]) }), old < expiry, date >= expiry { await refresh() }
        if screen == .street_icon, let shuffle = icon.value.flatMap({ ServerClock.date($0["next_shuffle_at"]) }), old < shuffle, date >= shuffle { await refresh() }
    }
    func open(_ screen: Screen, from origin: MemberTab = .settings) {
        revision = UUID(); self.screen = screen; self.origin = origin
        photo = nil; name = profile.value?["name"].string ?? ""; message = nil; result = nil
        confirmingLogout = false; revokeID = nil; loading = false
    }
    func back() -> MemberTab {
        let tab = screen == .invite ? origin : MemberTab.settings
        open(.settings); return tab
    }
    func refresh() async {
        guard !loading else { return }; loading = true
        let generation = revision, target = screen
        defer { if generation == revision { loading = false } }
        do {
            let operation = target == .invite ? "invite_list" : target == .street_icon ? "street_icon_get" : "profile_get"
            let value = try await api(operation, [:])
            guard generation == revision else { return }
            switch target {
            case .settings, .profile_edit:
                let old = profile.value?["name"].string ?? ""
                profile = .ready(value)
                if name == old { name = value["name"].string ?? "" }
                await image(value["avatar_path"], bucket: "avatars")
            case .street_icon:
                icon = .ready(value)
                await image(value["today_path"], bucket: "street-icons")
                await image(value["contribution_path"], bucket: "street-icons")
            case .invite:
                invites = .ready(value)
                if (result == "paused" && !value["paused"].bool) || (result == "limit" && (value["remaining"].number ?? 0) > 0) { result = nil; message = nil }
            }
        } catch {
            guard generation == revision else { return }
            switch target { case .settings, .profile_edit: profile.failed(); case .street_icon: icon.failed(); case .invite: invites.failed() }
        }
    }
    private func image(_ path: JSONValue, bucket: String) async {
        guard let path = path.string, images[path] == nil else { return }
        let generation = revision
        if let data = try? await fetchImage(bucket, path), generation == revision { images[path] = UIImage(data: data) }
    }
    func externalURL(_ kind: String) async -> URL? {
        if kind == "support" { return URL(string: "https://hello.dreamcloud.sh/support/") }
        do { policy = try await api("policy_get", [:]) }
        catch { message = Copy("txt.common.failed") }
        return policy?[kind + "_url"].string.flatMap(URL.init(string:))
    }
    func selectedPhoto(_ selected: Result<Data, Error>?) async {
        guard let selected, !busy else { return }
        do {
            let jpeg = try OnboardingPhoto.jpeg(selected.get())
            if screen == .profile_edit { photo = jpeg; result = nil; message = nil }
            else { await replaceIcon(jpeg) }
        } catch { result = screen == .profile_edit ? "upload_failed" : "failed"; message = Copy("txt.profile.upload_failed") }
    }
    func perform(_ work: () async throws -> Void) async {
        guard !busy else { return }
        guard !offline() else { message = Copy("txt.common.offline_write"); result = nil; return }
        let generation = revision
        busy = true; message = nil; result = nil
        defer { busy = false }
        do { try await work() }
        catch {
            guard generation == revision else { return }
            if error as? ClientFailure == .offline || offline() { message = Copy("txt.common.offline_write"); return }
            let word = (error as? APIError)?.word
            if word == "invite_limit" { result = "limit"; message = limitCopy }
            else if word == "invite_paused" { result = "paused"; message = Copy("txt.invite.paused") }
            else if word == "name_taken" { result = "taken"; message = Copy("txt.profile.name_taken") }
            else if word == "invalid_input", screen == .profile_edit, result != "upload_failed" {
                result = "invalid"; message = Copy("txt.profile.name_invalid", String(OnboardingRules.nameMinimum), String(OnboardingRules.nameMaximum))
            } else if result == "upload_failed" || result == "failed" { message = Copy("txt.profile.upload_failed") }
            else { message = OnboardingPresentation.failure(error, screen: .home) }
        }
    }
    func saveProfile() async {
        let draft = name, selected = photo, generation = revision
        await perform {
            guard OnboardingRules.validNameLength(draft) else { throw APIError("invalid_input") }
            let value = try await api("profile_save", ["name": .string(draft)])
            if generation == revision { profile = .ready(value) }
            if let selected {
                do { try await upload(selected, true) }
                catch { if generation == revision { result = "upload_failed" }; throw error }
            }
            guard generation == revision else { return }
            photo = nil; await refresh(); result = "saved"; message = Copy("txt.common.saved")
        }
    }
    func replaceIcon(_ jpeg: Data) async {
        let generation = revision
        await perform {
            do { try await upload(jpeg, false) }
            catch { if generation == revision { result = "failed" }; throw error }
            if generation == revision { await refresh() }
        }
    }
    func cancelLogout() { confirmingLogout = false }
    func confirmLogout() async {
        guard confirmingLogout else { return }; confirmingLogout = false
        await perform { try await logout() }
    }
    var history: [JSONValue] {
        guard case .array(let rows) = invites.value?["history"] else { return [] }
        return rows.filter { ["usable", "used"].contains($0["state"].string ?? "") }.sorted { ($0["created_at"].string ?? "") > ($1["created_at"].string ?? "") }
    }
    var current: JSONValue? {
        guard let value = invites.value?["current"], value != .null,
              let expiry = ServerClock.date(value["expires_at"]), expiry > now else { return nil }
        return value
    }
    var paused: Bool { invites.value?["paused"].bool == true || result == "paused" }
    var limited: Bool { result == "limit" || invites.value?["remaining"].number == 0 }
    var issueDisabled: Bool { busy || paused || limited }
    var qrUnavailable: Bool { ["st.error", "st.offline"].contains(invites.stateKey) }
    var expiryFraction: Double {
        guard let current, let end = ServerClock.date(current["expires_at"]),
              let row = history.first(where: { $0["id"] == current["id"] }),
              let start = ServerClock.date(row["created_at"]), end > start else { return 0 }
        return min(1, max(0, end.timeIntervalSince(now) / end.timeIntervalSince(start)))
    }
    var limitCopy: Copy { Copy("txt.invite.limit", String(InviteRules.windowDays), String(Int(invites.value?["weekly_limit"].number ?? 0))) }
    static func canReissue(_ row: JSONValue) -> Bool { ["usable", "expired"].contains(row["state"].string ?? "") }
    static func canRevoke(_ row: JSONValue) -> Bool { canReissue(row) }
    static func stateCopy(_ state: String) -> Copy {
        switch state { case "usable": Copy("txt.invite.state_usable"); case "expired": Copy("txt.invite.state_expired"); case "used": Copy("txt.invite.state_used"); default: Copy("txt.invite.state_revoked") }
    }
    func issue(id: String? = nil) async {
        guard !issueDisabled else { return }
        if let id, !history.contains(where: { $0["id"].string == id && Self.canReissue($0) }) { return }
        await perform {
            let value = try await submit(id.map { ["id": .string($0)] } ?? [:])
            // 再発行済みの古いQRを、一覧の取り直し失敗で復活させない。
            if case .object(var list) = invites.value {
                list["current"] = value["code"].string != nil ? value : .null
                invites = .ready(.object(list))
            }
            await refresh()
        }
    }
    func askRevoke(_ row: JSONValue) { if Self.canRevoke(row) { revokeID = row["id"].string } }
    func cancelRevoke() { revokeID = nil }
    func confirmRevoke() async {
        guard let id = revokeID else { return }; revokeID = nil
        await perform {
            _ = try await api("invite_revoke", ["id": .string(id)])
            if case .object(var list) = invites.value {
                if list["current"]?["id"].string == id { list["current"] = .null }
                list["history"] = .array(history.map { row in
                    guard row["id"].string == id, case .object(var item) = row else { return row }
                    item["state"] = .string("revoked"); return .object(item)
                })
                invites = .ready(.object(list))
            }
            await refresh()
        }
    }
    static func date(_ value: JSONValue) -> String {
        guard let date = ServerClock.date(value) else { return "" }
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "ja_JP"); formatter.timeZone = TimeZone(identifier: "Asia/Tokyo"); formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}
