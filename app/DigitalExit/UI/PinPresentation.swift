import Foundation
import Observation
import UIKit

// spec/03 §1-5。業務の数はここから参照する。
enum PinRules {
    static let bodyMinimum = 4, bodyMaximum = 500  // spec/03 §1-5：4〜500文字（オーナーの決定 2026-12-08）
    static let durations = [15, 30, 60, 180, 360, 720, 1440]
    static let durationKeys = ["txt.pin.duration_15m", "txt.pin.duration_30m", "txt.pin.duration_1h", "txt.pin.duration_3h", "txt.pin.duration_6h", "txt.pin.duration_12h", "txt.pin.duration_24h"]
    static let daily = 8, active = 2, recruiting = 1
    static let capacityMinimum = 1, capacityMaximum = 100, capacityInitial = 12
}

enum PinSheetLevel { case half, threeQuarter, full }

struct PinRecord: Identifiable, Equatable {
    var value: JSONValue
    var id: String { value["id"].string ?? "" }
    var host: JSONValue { value["host"] }
    var body: String { value["body"].string ?? "" }
    var recruiting: Bool { value["recruiting"].bool }
    var mine: Bool { state == "host" }
    var state: String { value["my_state"].string ?? "none" }
    var arrived: [JSONValue] { value["arrived"].list }
    var planned: [JSONValue] { value["planned"].list }
    var arrivedCount: Int { Int(value["counts"]["arrived"].number ?? 0) }
    var capacity: Int? { value["capacity"].number.map(Int.init) }
    var full: Bool { capacity.map { arrivedCount + Int(value["counts"]["planned"].number ?? 0) + 1 >= $0 } ?? false }
    var expires: Date { ServerClock.date(value["expires_at"]) ?? .distantPast }
    var place: GeoCoordinate? { value["place"].coordinate }
    var section: HomeSection { mine ? .mine : !recruiting ? .plain : ["planned", "arrived"].contains(state) ? .joined : .recruiting }
    var main: PinMain { mine ? .edit : !recruiting ? .none : state == "planned" ? .arrive : state == "arrived" ? .leave : full ? .full : .join }
    var counts: String { PinText.count(arrivedCount, capacity) }
}
enum HomeSection: String, CaseIterable {
    case mine, recruiting, plain, joined
    var identifier: String {
        switch self { case .mine: "home.section.mine"; case .recruiting: "home.section.recruiting"; case .plain: "home.section.plain"; case .joined: "home.section.joined" }
    }
    var emptyIdentifier: String {
        switch self { case .mine: "home.section.mine.st.empty"; case .recruiting: "home.section.recruiting.st.empty"; case .plain: "home.section.plain.st.empty"; case .joined: "home.section.joined.st.empty" }
    }
    var copy: Copy {
        switch self { case .mine: Copy("txt.home.section_mine"); case .recruiting: Copy("txt.home.section_recruiting"); case .plain: Copy("txt.home.section_plain"); case .joined: Copy("txt.home.section_joined") }
    }
}
enum PinMain: String {
    case join, full, arrive, leave, edit, none, working
    var identifier: String {
        switch self { case .join: "pin.act.main.st.join"; case .full: "pin.act.main.st.full"; case .arrive: "pin.act.main.st.arrive"; case .leave: "pin.act.main.st.leave"; case .edit: "pin.act.main.st.edit"; case .none: "pin.act.main.st.none"; case .working: "pin.act.main.st.working" }
    }
    var copy: Copy {
        switch self { case .join: Copy("txt.pin.join"); case .full: Copy("txt.pin.full"); case .arrive: Copy("txt.pin.arrive"); case .leave: Copy("txt.pin.leave"); case .edit: Copy("txt.pin.edit"); case .none: Copy(""); case .working: Copy("txt.common.saving") }
    }
}
enum PinText {
    static func count(_ arrived: Int, _ capacity: Int?) -> String {
        // 正本の1行にある定員あり／なしの二つの書式を選ぶ。
        let formats = Copy("txt.pin.count_format").text.components(separatedBy: "\u{3002}")
        let format = capacity == nil ? formats.last!.components(separatedBy: "\u{306f}").last! : formats[0]
        return format.replacingOccurrences(of: "\u{ff08}\u{73fe}\u{5730}\u{306e}\u{4eba}\u{6570}\u{ff09}", with: String(arrived))
            .replacingOccurrences(of: "\u{ff08}\u{5b9a}\u{54e1}\u{ff09}", with: capacity.map(String.init) ?? "")
    }
}
struct PinDraft: Equatable {
    var original: PinRecord?
    var body = ""
    var durationEnabled = false
    var durationIndex = 0
    var recruiting = false
    var capacityEnabled = false
    var capacity = PinRules.capacityInitial
    var place: GeoCoordinate?
    init(pin: PinRecord? = nil) {
        original = pin
        if let pin { body = pin.body; recruiting = pin.recruiting; capacityEnabled = pin.capacity != nil; capacity = pin.capacity ?? PinRules.capacityInitial; place = pin.place }
    }
    var payload: [String: JSONValue] {
        var result: [String: JSONValue] = ["body": .string(body.trimmingCharacters(in: .whitespacesAndNewlines)), "recruiting": .bool(recruiting)]
        if let place { result["place"] = place.json }
        if let original {
            result["id"] = original.value["id"]; result["version"] = original.value["version"]
            // 変えた項目を1回で送る。募集を切ると capacity はサーバーが null にする。
            if recruiting { result["capacity"] = capacityEnabled ? .number(Double(capacity)) : .null }
            for key in ["body", "place", "recruiting", "capacity"] where result[key] == original.value[key] { result.removeValue(forKey: key) }
        } else {
            result["duration_min"] = .number(Double(durationEnabled ? PinRules.durations[durationIndex] : PinRules.durations.last!))
            if recruiting { result["capacity"] = capacityEnabled ? .number(Double(capacity)) : .null }
        }
        return result
    }
}
extension GeoCoordinate {
    var json: JSONValue { .object(["lat": .number(latitude), "lon": .number(longitude)]) }
}

@MainActor @Observable final class PinPresentation {
    enum Surface { case none, detail, edit, place }
    var surface: Surface = .none
    var pins: [PinRecord] = []
    var selected: PinRecord?
    var draft = PinDraft()
    var candidate: GeoCoordinate? { didSet { if candidate != oldValue { outsideNoticeDismissed = false } } }
    var outsideNoticeDismissed = false
    var placeCenter: GeoCoordinate?
    var focus: GeoCoordinate?
    var focusRevision = UUID()
    var street: JSONValue?
    var draftHost: JSONValue = .null
    var remaining: Int?
    var homeLoad: LoadPresentation<Bool> = .loading
    var detailLoad: LoadPresentation<Bool> = .loading
    var homeNotice: Copy?
    var notice: Copy?
    var errorWord: String?
    var working = false
    var sheetLevel: PinSheetLevel = .half
    var expanded: Bool {
        get { sheetLevel == .full }
        set { sheetLevel = newValue ? .full : .half }
    }
    var editingBody = false
    var counter: String?
    var joined = false
    var joinedUnknown = false
    var deleteVisible = false
    var blockTarget: String?
    var now: Date
    var images: [StorageImage: UIImage] = [:]
    var fetchImage: (@MainActor (StorageImage) async throws -> Data)?
    var homeVisible = false
    private let api: @MainActor (String, [String: JSONValue]) async throws -> JSONValue
    private let submit: @MainActor (CommandKind, [String: JSONValue]) async throws -> JSONValue
    private let offline: @MainActor () -> Bool
    private let restrictedUntil: @MainActor () -> Date?
    private let refreshAccount: @MainActor () async -> Void
    private let feedback: @MainActor () -> Void
    private var fetchingHome = false
    private var detailGeneration = UUID()
    init(now: Date = Date(), offline: @escaping @MainActor () -> Bool = { false },
         restrictedUntil: @escaping @MainActor () -> Date? = { nil }, refreshAccount: @escaping @MainActor () async -> Void = {},
         feedback: @escaping @MainActor () -> Void = { UINotificationFeedbackGenerator().notificationOccurred(.success) },
         api: @escaping @MainActor (String, [String: JSONValue]) async throws -> JSONValue,
         submit: @escaping @MainActor (CommandKind, [String: JSONValue]) async throws -> JSONValue) {
        self.now = now; self.offline = offline; self.restrictedUntil = restrictedUntil; self.refreshAccount = refreshAccount
        self.feedback = feedback; self.api = api; self.submit = submit
    }
    var area: StreetArea? { street.flatMap { try? StreetArea(response: $0) } }
    var outside: Bool { candidate.map { !contains($0) } ?? false }
    var mapNotice: Copy? {
        if surface == .edit { return notice }
        if surface == .place, outside, !outsideNoticeDismissed { return Copy("txt.pin.place_outside") }
        return nil
    }
    func dismissMapNotice() {
        if surface == .place { outsideNoticeDismissed = true } else { notice = nil }
    }
    var canCancelAttendance: Bool { main == .arrive && notice == nil }
    var canPlace: Bool { candidate != nil && !outside && area != nil }
    func contains(_ coordinate: GeoCoordinate) -> Bool {
        guard let area else { return false }
        return StreetArea.signedDistance(StreetProjection.project(coordinate), polygon: area.polygon) >= 0
    }
    func rows(_ section: HomeSection) -> [PinRecord] { pins.filter { $0.expires > now && $0.section == section }.sorted {
        (ServerClock.date($0.value["created_at"]) ?? .distantPast) > (ServerClock.date($1.value["created_at"]) ?? .distantPast)
    } }
    var main: PinMain { working ? .working : errorWord == "own_pin" ? .none : errorWord == "full" ? .full : selected?.main ?? .none }
    func refreshHome() async {
        guard !fetchingHome else { return }
        fetchingHome = true; defer { fetchingHome = false }
        do {
            let list = try await api("pin_list", [:])
            guard case .array(let values) = list["pins"] else { throw ClientFailure.invalidResponse }
            pins = values.map { PinRecord(value: $0) }
            let invites = try await api("invite_list", [:])
            guard let count = invites["remaining"].number else { throw ClientFailure.invalidResponse }
            remaining = Int(count); homeLoad = pins.isEmpty ? .empty(Copy("txt.home.empty")) : .ready(true); homeNotice = nil
            await loadImages()
        } catch { homeLoad.failed(); homeNotice = homeLoad.stateKey == "st.error" ? Copy("txt.common.failed") : Copy("txt.common.offline_read") }
    }
    func open(_ pin: PinRecord) async {
        guard prepareOpen(pin) else { return }
        await refreshDetail()
    }
    // Home から開くときは、地図へ移る前に sheet の状態を決めておき、移る動きと sheet が同時に出るようにする。
    @discardableResult func prepareOpen(_ pin: PinRecord) -> Bool {
        guard !working else { return false }
        selected = pin; surface = .detail; sheetLevel = .half; joined = false; notice = nil; errorWord = nil
        focus = pin.place; focusRevision = UUID(); detailLoad = .ready(true); detailGeneration = UUID()
        return true
    }
    func refreshDetail() async {
        guard !working else { return }
        guard surface == .detail, let selected else { return }
        let generation = detailGeneration
        do {
            let value = try await api("pin_get", ["id": selected.value["id"]])
            guard generation == detailGeneration, surface == .detail else { return }
            try accept(value); detailLoad = .ready(true); notice = nil; errorWord = nil
            if joined { joinedUnknown = !["planned", "arrived"].contains(self.selected?.state ?? "") }
            await loadImages()
        } catch {
            guard generation == detailGeneration else { return }
            detailLoad.failed(); await failure(error, writing: false)
            if joined { joinedUnknown = true }
        }
    }
    func refreshSignal() async {
        if homeVisible { await refreshHome() }
        if surface == .detail { await refreshDetail() }
    }
    func tick(_ date: Date) {
        now = date
        if pins.contains(where: { $0.expires <= now }) {
            pins.removeAll { $0.expires <= now }
        }
        if let selected, selected.expires <= now, surface == .detail { errorWord = "not_found"; notice = Copy("txt.pin.gone") }
    }
    func beginCreate() async {
        guard prepareCreate() else { return }
        await loadCreate()
    }
    @discardableResult func prepareCreate() -> Bool {
        guard !working else { return false }
        draft = PinDraft(); surface = .edit; sheetLevel = .half; clearEditingState()
        return true
    }
    func loadCreate() async {
        await fetchStreet()
        if let profile = try? await api("profile_get", [:]) { draftHost = profile; await loadImages() }
    }
    func beginEdit() async {
        guard let selected, selected.mine else { return }
        draftHost = selected.host; draft = PinDraft(pin: selected); surface = .edit; sheetLevel = .half; clearEditingState(); await fetchStreet()
    }
    private func clearEditingState() { editingBody = false; notice = nil; errorWord = nil; expanded = false; counter = nil; deleteVisible = false; detailGeneration = UUID() }
    func fetchStreet() async {
        do { street = try await api("street_get", [:]); if area == nil { notice = Copy("txt.map.area_unpublished") } }
        catch { await failure(error, writing: false) }
    }
    // 編集の × は、編集の前に見ていた PIN の sheet へ戻る（sheet は小さい高さ）。作成の × は閉じる。
    func closeEditor() {
        guard draft.original != nil, selected != nil else { close(); return }
        draft = PinDraft(); candidate = nil; deleteVisible = false; clearEditingState(); sheetLevel = .half; surface = .detail
        focus = selected?.place; focusRevision = UUID()
    }
    func close() { surface = .none; draft = PinDraft(); candidate = nil; joined = false; deleteVisible = false; blockTarget = nil; clearEditingState() }
    func beginPlace(current: GeoCoordinate?) {
        guard area != nil, !working else { return }
        candidate = draft.place
        placeCenter = draft.place ?? current.flatMap { contains($0) ? $0 : nil } ?? area?.reviewCoordinate
        surface = .place; notice = nil
    }
    // 場所を選び終えたら、sheet は小さい高さで下から出す。
    func backFromPlace() { candidate = nil; sheetLevel = .half; surface = .edit }
    func finishPlace() {
        guard canPlace, let candidate else { return }
        draft.place = candidate; focus = candidate; focusRevision = UUID(); sheetLevel = .half; surface = .edit; self.candidate = nil; feedback()
    }
    func stepDuration(_ delta: Int) { draft.durationIndex = max(0, min(PinRules.durations.count - 1, draft.durationIndex + delta)) }
    func stepCapacity(_ delta: Int) { draft.capacity = max(PinRules.capacityMinimum, min(PinRules.capacityMaximum, draft.capacity + delta)) }
    var bodyIsValid: Bool {
        let text = draft.body.trimmingCharacters(in: .whitespacesAndNewlines)
        let scalars = text.unicodeScalars
        return (PinRules.bodyMinimum...PinRules.bodyMaximum).contains(scalars.count)
            && !scalars.contains { $0.properties.generalCategory == .control && $0.value != 10 && $0.value != 9 }
    }
    func save() async {
        guard surface == .edit, !working else { return }
        guard bodyIsValid else { errorWord = "invalid_input"; notice = Copy("txt.pin.body_required"); return }
        guard await writable(restricted: true) else { return }
        guard area != nil else { notice = Copy("txt.map.area_unpublished"); return }
        guard draft.place != nil else { errorWord = "invalid_input"; notice = Copy("txt.common.failed"); return }
        working = true; detailGeneration = UUID(); defer { working = false }
        do {
            let value = try await submit(draft.original == nil ? .pinCreate : .pinEdit, draft.payload)
            editingBody = false; try accept(value); draft = PinDraft(); surface = .detail; detailLoad = .ready(true); sheetLevel = .half
            focus = selected?.place; focusRevision = UUID(); notice = nil; errorWord = nil; await loadImages()
        } catch { await failure(error) }
    }
    func attend(_ action: String) async {
        guard !working, let selected, !selected.mine else { return }
        guard await writable() else { return }
        working = true; detailGeneration = UUID(); defer { working = false }
        do {
            let value = try await submit(.pinAttend, ["id": selected.value["id"], "action": .string(action)])
            try accept(value); errorWord = nil; notice = nil
            if action == "join", surface == .detail { joined = true; joinedUnknown = !["planned", "arrived"].contains(self.selected?.state ?? "") }
            await loadImages()
        } catch { await failure(error) }
    }
    func setRecruiting(_ enabled: Bool) async {
        guard !working, let selected, selected.mine, await writable(restricted: true) else { return }
        working = true; detailGeneration = UUID(); defer { working = false }
        do { try accept(try await submit(.pinEdit, ["id": selected.value["id"], "version": selected.value["version"], "recruiting": .bool(enabled)])); errorWord = nil; notice = nil }
        catch { await failure(error) }
    }
    func cancelDelete() { deleteVisible = false }
    func confirmDelete() async {
        guard !working, let pin = draft.original, pin.mine else { return }
        deleteVisible = false
        guard await writable() else { return }
        working = true; detailGeneration = UUID(); defer { working = false }
        do {
            let value = try await submit(.pinDelete, ["id": pin.value["id"]])
            guard value["deleted"].bool else { throw ClientFailure.invalidResponse }
            pins.removeAll { $0.id == pin.id }; selected = nil; close()
        } catch { await failure(error) }
    }
    func requestBlock() { if selected?.mine == false { blockTarget = selected?.host["id"].string } }
    func cancelBlock() { blockTarget = nil }
    func confirmBlock() async {
        guard !working, let target = blockTarget else { return }; blockTarget = nil
        guard await writable() else { return }
        working = true; detailGeneration = UUID(); defer { working = false }
        do {
            let value = try await api("block_set", ["id": .string(target), "blocked": .bool(true)])
            guard value["blocked"].bool else { throw ClientFailure.invalidResponse }
            pins.removeAll { $0.host["id"] == .string(target) }; selected = nil; close()
        } catch { await failure(error) }
    }
    private func writable(restricted: Bool = false) async -> Bool {
        notice = nil; errorWord = nil
        if offline() { notice = Copy("txt.common.offline_write"); errorWord = "offline"; return false }
        if restricted, let until = restrictedUntil(), until > now { await failure(APIError("posting_restricted")); return false }
        return true
    }
    private func accept(_ value: JSONValue) throws {
        guard value["id"].string != nil, value["my_state"].string != nil else { throw ClientFailure.invalidResponse }
        let pin = PinRecord(value: value); selected = pin
        pins.removeAll { $0.id == pin.id }; pins.append(pin)
    }
    private func failure(_ error: Error, writing: Bool = true) async {
        let word = (error as? APIError)?.word ?? (error as? ClientFailure == .offline ? "offline" : "request_failed")
        errorWord = word
        switch word {
        case "offline" where !writing: notice = Copy("txt.common.offline_read")
        case "not_found": notice = Copy("txt.pin.gone")
        case "daily_limit": notice = Copy("txt.err.daily_limit", String(PinRules.daily))
        case "full": notice = Copy("txt.pin.full")
        case "not_recruiting": notice = Copy("txt.err.not_recruiting")
        case "recruit_limit": notice = Copy("txt.err.recruit_limit")
        case "active_limit": notice = Copy("txt.err.active_limit", String(PinRules.active))
        case "own_pin": notice = nil; await refreshAccount()
        case "membership_required": notice = nil; await refreshAccount()
        case "posting_restricted":
            await refreshAccount()
            notice = Copy("txt.common.restricted", restrictedUntil().map { ChatDate.text($0, key: "txt.format.datetime", now: now) } ?? "")
        default: notice = OnboardingPresentation.failure(error, screen: .home) ?? Copy("txt.common.failed")
        }
    }
    func loadImages() async {
        guard let fetchImage else { return }
        let people = [draftHost] + (pins + (selected.map { [$0] } ?? [])).flatMap { [$0.host] + $0.arrived + $0.planned }
        let paths = Set(people.compactMap { $0.storageImage() })
        images = images.filter { paths.contains($0.key) }
        for path in paths where images[path] == nil {
            if let data = try? await fetchImage(path), let image = UIImage(data: data) { images[path] = image }
        }
    }
}
