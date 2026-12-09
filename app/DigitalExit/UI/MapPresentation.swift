import Foundation
import Observation
import UIKit

// spec/03 §1-4・§1-10。表示の時間と取得の間隔。
enum MapRules {
    static let refresh: TimeInterval = 30
    static let signalInterval: TimeInterval = 5
    static let presenceLifetime: TimeInterval = 600
    static let fadeAfter: TimeInterval = 300
    static let minimumOpacity = 0.3
    static let entryMinimum: TimeInterval = 3
    static let entryResultDuration: TimeInterval = 3
}

extension JSONValue {
    var list: [JSONValue] { if case .array(let values) = self { values } else { [] } }
    var coordinate: GeoCoordinate? {
        guard let lat = self["lat"].number, let lon = self["lon"].number else { return nil }
        let point = GeoCoordinate(latitude: lat, longitude: lon)
        return point.valid ? point : nil
    }
}

@MainActor @Observable final class MapPresentation {
    var street: JSONValue?
    var presence: JSONValue?
    var pins: JSONValue?
    var load: LoadPresentation<Bool> = .loading
    var expanded: Int?
    var visible = false
    var entryVisible = false
    var entryStatus = "entry.st.reading"
    var entryCopy = Copy("txt.entry.reading")
    var entryBusy = false
    // 入街は iOS の読み取りの画面だけで進める。読み取りのない場面（失敗・位置情報の拒否・審査用）だけ alert を出す。
    static let alertStatuses: Set<String> = ["entry.st.nfc_failed", "entry.st.network_failed", "entry.st.location_denied", "entry.st.review"]
    var entryAlertVisible: Bool { entryVisible && Self.alertStatuses.contains(entryStatus) }
    var exitVisible = false
    var located: GeoCoordinate?
    var locateFailed = false
    var overlayToast: Copy?
    var notice: Copy?
    var now: Date
    var images: [StorageImage: UIImage] = [:]
#if DEBUG
    var sampleState: VisitLocationState?
    var sampleJoined: Bool?
    var sampleStickerName: String?
#endif
    var stickerName: String? {
#if DEBUG
        if let sampleStickerName { return sampleStickerName }
#endif
        return visit?.stickerName
    }
    var displayState: VisitLocationState {
#if DEBUG
        if let sampleState { return sampleState }
#endif
        return visit?.state ?? .notJoined
    }
    var showsJoined: Bool {
#if DEBUG
        if let sampleJoined { return sampleJoined }
#endif
        return visit?.showsJoined == true
    }
    var ghost: Bool {
#if DEBUG
        if let sampleState { return sampleState == .ghost }
#endif
        return visit?.ghost == true
    }
    let visit: VisitCoordinator?
    private let fetch: @MainActor (String) async throws -> JSONValue
    var fetchImage: (@MainActor (StorageImage) async throws -> Data)?
    private let locator: MapLocator
    private let clock: ClockSource
    private let sleep: @Sendable (TimeInterval) async throws -> Void
    private let feedback: @MainActor (Bool) -> Void
    private var presenceTick: TimeInterval?
    private var pinTick: TimeInterval?
    private var fetching = false
    // 気配を取りに行っている間（地図に「気配を更新中…」を出す。オーナーの指示 2026-12-08）。
    private(set) var presenceUpdating = false
    private var readNoticeKey: String?
    private var generation = UUID()
    private var entryTask: Task<Void, Never>?

    init(visit: VisitCoordinator?, locator: MapLocator, clock: ClockSource = .continuous,
         fetch: @escaping @MainActor (String) async throws -> JSONValue,
         sleep: @escaping @Sendable (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0)) },
         feedback: @escaping @MainActor (Bool) -> Void = { success in
             if success { UINotificationFeedbackGenerator().notificationOccurred(.success) }
             else { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
         }) {
        self.visit = visit; self.locator = locator; self.clock = clock; self.fetch = fetch
        self.sleep = sleep; self.feedback = feedback; now = clock.wall()
    }
    func show() async {
        visible = true; presenceTick = nil; pinTick = nil
        await refresh()
    }
    func hide() { visible = false; expanded = nil; generation = UUID() }
    func tick() async { now = clock.wall(); await refresh() }
    func refresh(signal: Bool = false, retry: Bool = false) async {
        guard visible, !fetching else { return }
        let tick = clock.monotonic(), id = generation
        let getPresence = !signal && (presenceTick == nil || tick - presenceTick! >= MapRules.refresh)
        let getPins = pinTick == nil || tick - pinTick! >= (signal ? MapRules.signalInterval : MapRules.refresh)
        guard getPresence || getPins || retry else { return }
        fetching = true; defer { fetching = false }
        var failure: Copy?
        if street == nil || retry {
            do { let value = try await fetch("street_get"); if id == generation { street = value } }
            catch { failure = Self.readFailure(error) }
        }
        if getPresence {
            presenceTick = tick
            presenceUpdating = true; defer { presenceUpdating = false }
            do {
                let value = try await fetch("presence_get")
                guard value["count"].number != nil, case .array = value["groups"] else { throw ClientFailure.invalidResponse }
                if id == generation { presence = value; expanded = nil }
            } catch { failure = Self.readFailure(error) }
        }
        if getPins || retry {
            pinTick = tick
            do {
                let value = try await fetch("pin_list")
                guard case .array = value["pins"] else { throw ClientFailure.invalidResponse }
                if id == generation { pins = value }
            } catch { failure = Self.readFailure(error) }
        }
        guard id == generation else { return }
        if let failure { load.failed(); notice = failure; readNoticeKey = failure.key }
        else {
            load = .ready(true)
            if activePins.isEmpty && groups.isEmpty { load = .empty(Copy("")) }
            if notice?.key == readNoticeKey { notice = nil }; readNoticeKey = nil
        }
        await loadImages()
    }
    func loadImages() async {
        guard visible, let fetchImage else { return }
        let id = generation
        var paths: Set<StorageImage> = []
        for member in groups.flatMap({ $0["members"].list }) {
            if let path = member.storageImage("icon", bucket: "street-icons") { paths.insert(path) }
        }
        for pin in activePins {
            for person in [pin["host"]] + pin["arrived"].list {
                if let path = person.storageImage() { paths.insert(path) }
            }
        }
        images = images.filter { paths.contains($0.key) }
        for path in paths where images[path] == nil {
            guard let data = try? await fetchImage(path), let image = UIImage(data: data) else { continue }
            guard visible, id == generation else { return }
            images[path] = image
        }
    }
    var groups: [JSONValue] { (presence?["groups"].list ?? []).map { group in
        guard case .object(var fields) = group else { return JSONValue.null }
        fields["members"] = .array(group["members"].list.filter { (ServerClock.date($0["expires_at"]) ?? .distantPast) > now })
        return .object(fields)
    }.filter { !$0["members"].list.isEmpty } }
    var activePins: [JSONValue] { (pins?["pins"].list ?? []).filter { (ServerClock.date($0["expires_at"]) ?? .distantPast) > now } }
    static func opacity(expires: Date, now: Date) -> Double {
        let remaining = expires.timeIntervalSince(now)
        guard remaining > 0 else { return 0 }
        let fade = MapRules.presenceLifetime - MapRules.fadeAfter
        return min(1, MapRules.minimumOpacity + (1 - MapRules.minimumOpacity) * remaining / fade)
    }
    func opacity(_ group: JSONValue) -> Double {
        guard let newest = group["members"].list.compactMap({ ServerClock.date($0["expires_at"]) }).max() else { return 0 }
        return Self.opacity(expires: newest, now: now)
    }
    static func reportable(_ member: JSONValue) -> Bool { member["icon_id"].string != nil }
    func expand(_ index: Int) { expanded = index }
    func backgroundTapped() { expanded = nil }
    func selectPin() { feedback(false) }
    func touchDown() { feedback(false) }
    func presenceTapped(_ index: Int) { /* 短押しでは展開・遷移しない。感触は touchDown。 */ }
    func presenceLongPressed(_ index: Int) { expand(index) }
    func requestSwitch(review: Bool) {
        guard !entryBusy, visit?.state != .exiting else { return }
        if visit?.showsJoined == true { exitVisible = true }
        else {
            entryVisible = true
            if review { entryStatus = "entry.st.review"; entryCopy = Copy("txt.entry.review_note") }
            else { startEntry() }
        }
    }
    func closeEntry() {
        entryVisible = false
        if visit?.cancelEntryBeforeSending() != false { entryTask?.cancel() }
    }
    func startEntry() {
        guard !entryBusy else { return }
        entryBusy = true; entryStatus = "entry.st.reading"; entryCopy = Copy("txt.entry.reading")
        entryTask = Task { await runEntry() }
    }
    func runEntry() async {
        guard !Task.isCancelled else { entryBusy = false; return }
        guard let visit else { entryBusy = false; return }
        await visit.enter()
        if visit.entryState == nil && visit.nfcStartedAt == nil && visit.state == .permissionRequired {
            entryStatus = "entry.st.location_denied"; entryCopy = Copy("txt.entry.location_denied"); entryBusy = false; return
        }
        guard let result = visit.entryState else {
            // 失敗は alert に出し、利用者が「もう一度」か「キャンセル」を押すまで残す。
            if let word = visit.messageKey {
                entryStatus = "entry.st.network_failed"; entryCopy = Self.errorCopy(word); entryBusy = false; return
            }
            entryVisible = false; entryBusy = false; return
        }
        if result == "entry.st.success", let started = visit.nfcStartedAt {
            let remaining = MapRules.entryMinimum - (clock.monotonic() - started)
            if remaining > 0 { try? await sleep(remaining) }
        }
        entryStatus = result
        entryCopy = Copy(result == "entry.st.success" ? "txt.entry.success" : result == "entry.st.nfc_failed" ? "txt.entry.nfc_failed" : "txt.entry.network_failed")
        guard result == "entry.st.success" else { entryBusy = false; return }
        feedback(true)
        try? await sleep(MapRules.entryResultDuration)
        entryVisible = false; entryBusy = false
    }
    func cancelExit() { exitVisible = false }
    func confirmExit() async { exitVisible = false; try? await visit?.exit() }
    func selectGhost(_ ghost: Bool) async { await visit?.selectGhost(ghost) }
    func locate(review: Bool) async {
        var coordinate: GeoCoordinate?
        if review {
            guard let street, let area = try? StreetArea(response: street) else { notice = Copy("txt.map.area_unpublished"); return }
            coordinate = area.reviewCoordinate
        }
        let result = await locator.locate(reviewCoordinate: coordinate)
        locateFailed = result == .failed
        if case .located(let value) = result { located = value; notice = nil }
        else if let key = result.messageKey { notice = Copy(key) }
    }
    func toast(offline: Bool, external: String?) -> Copy? {
        if offline { return Copy("txt.state.offline") }
        if let notice { return notice }
        if let external { return Copy(external) }
        if let word = visit?.messageKey { return Self.errorCopy(word) }
        return Self.stateToast(displayState)
    }
    static func stateToast(_ state: VisitLocationState) -> Copy? {
        switch state {
        case .notJoined, .observing, .ghost, .switchingToGhost, .switchingToPublic: nil
        default: Copy(state.messageKey)
        }
    }
    static func readFailure(_ error: Error) -> Copy {
        if error as? ClientFailure == .offline { return Copy("txt.state.offline") }
        return errorCopy((error as? APIError)?.word ?? "txt.common.failed")
    }
    static func errorCopy(_ word: String) -> Copy {
        if word.hasPrefix("txt.") { return Copy(word) }
        switch word {
        case "inactive_sticker": return Copy("txt.entry.sticker_inactive")
        case "area_unpublished": return Copy("txt.map.area_unpublished")
        default: return OnboardingPresentation.failure(APIError(word), screen: .home) ?? Copy("txt.common.failed")
        }
    }
}
