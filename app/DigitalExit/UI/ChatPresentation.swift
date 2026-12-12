import Foundation
import Observation
import UIKit

// spec/03 §1-6・§1-3、spec/04 §7。
enum ChatRules {
    static let mentionLimit = 5
    static let lifetime: TimeInterval = 72 * 60 * 60
    static let levelInterval: TimeInterval = 30 * 60
    static let levelBatch = 100
}

struct ChatMessage: Identifiable, Equatable {
    let id: String
    var value: JSONValue
    init?(_ value: JSONValue) {
        guard let id = value["id"].string, ServerClock.date(value["created_at"]) != nil,
              ["post", "arrival"].contains(value["kind"].string ?? "") else { return nil }
        self.id = id; self.value = value
    }
    var created: Date { ServerClock.date(value["created_at"])! }
    var author: JSONValue { value["author"] }
    var mine: Bool { value["mine"].bool }
    var arrival: Bool { value["kind"] == .string("arrival") }
    var cursor: JSONValue { .object(["created_at": value["created_at"], "id": .string(id)]) }
    func level(now: Date) -> Int? {
        guard let since = ServerClock.date(value["level_since"]) else { return nil }
        return max(1, Int(now.timeIntervalSince(since) / ChatRules.levelInterval) + 1)
    }
}

@MainActor @Observable final class ChatPresentation {
    var messages: [ChatMessage] = []
    var load: LoadPresentation<Bool> = .loading
    var hasMore = false
    var body = ""
    var candidates: [JSONValue] = []
    var selected: [JSONValue] = []
    // MapScreenの既存の枠を固定するため保持。実操作の展開はhistoryDraggingとmask内で完結する。
    var expanded = false
    var historyDragging = false
    var readingHistory = false
    var keyboard = false
    var newMessages = false
    var jumpRevision = UUID()
    var sending = false
    var writing = false
    var error: Copy?
    var mentionLimit = false
    var readNotice: Copy?
    var blockTarget: String?
    var visible = false
    var visibleAuthors: Set<String> = []
    var now: Date
    var images: [StorageImage: UIImage] = [:]
    var fetchImage: (@MainActor (StorageImage) async throws -> Data)?
    private let api: @MainActor (String, [String: JSONValue]) async throws -> JSONValue
    private let submit: @MainActor ([String: JSONValue]) async throws -> JSONValue
    private let offline: @MainActor () -> Bool
    private let restrictedUntil: @MainActor () -> Date?
    private let refreshAccount: @MainActor () async -> Void
    private let clock: ClockSource
    private let serverNow: (@MainActor () async throws -> Date)?
    private var serverAnchor: (Date, TimeInterval)?
    private var lastFetch: TimeInterval?
    private var fetching = false
    private var generation = UUID()
    private var searchGeneration = UUID()
    private var pendingSignal = false
    private var fetched = false
    private var rejectedRestrictionUntil: Date?
    init(clock: ClockSource = .continuous,
         serverNow: (@MainActor () async throws -> Date)? = nil,
         offline: @escaping @MainActor () -> Bool = { false },
         restrictedUntil: @escaping @MainActor () -> Date? = { nil },
         refreshAccount: @escaping @MainActor () async -> Void = {},
         api: @escaping @MainActor (String, [String: JSONValue]) async throws -> JSONValue,
         submit: @escaping @MainActor ([String: JSONValue]) async throws -> JSONValue) {
        self.clock = clock; self.serverNow = serverNow; self.offline = offline; self.restrictedUntil = restrictedUntil
        self.refreshAccount = refreshAccount; self.api = api; self.submit = submit; now = clock.wall()
    }
    var restricted: Bool { restrictedUntil().map { $0 > now } == true }
    var restrictionCopy: Copy { Copy("txt.common.restricted", restrictedUntil().map { ChatDate.text($0, key: "txt.format.datetime", now: now) } ?? "") }
    var showsEmpty: Bool { messages.isEmpty && !["st.loading", "st.error"].contains(load.stateKey) }
    var showsJump: Bool { readingHistory || newMessages }
    var query: String? {
        guard let at = body.lastIndex(of: "@") else { return nil }
        let suffix = String(body[body.index(after: at)...])
        guard !suffix.contains(where: { $0.isWhitespace }), suffix.unicodeScalars.count <= OnboardingRules.nameMaximum else { return nil }
        return suffix
    }
    func show() async { visible = true; lastFetch = nil; await refresh() }
    func hide() { visible = false; generation = UUID(); searchGeneration = UUID(); candidates = []; keyboard = false; historyDragging = false }
    func scrollStarted(expand: Bool = true) { historyDragging = expand; readingHistory = true }
    func scrollEnded(awayFromLatest: Bool) {
        historyDragging = false; readingHistory = awayFromLatest
        if !awayFromLatest { newMessages = false }
    }
    func jumpLatest() { expanded = false; readingHistory = false; newMessages = false; jumpRevision = UUID() }
    func tick(now: Date? = nil) async {
        self.now = now ?? serverAnchor.map { $0.0.addingTimeInterval(clock.monotonic() - $0.1) } ?? clock.wall()
        if error?.key == "txt.common.restricted", rejectedRestrictionUntil != nil, !restricted { error = nil; rejectedRestrictionUntil = nil }
        // 1秒ごとの tick で期限切れがないときは、監視中の一覧を書き換えない。
        if messages.contains(where: { self.now.timeIntervalSince($0.created) >= ChatRules.lifetime }) {
            messages.removeAll { self.now.timeIntervalSince($0.created) >= ChatRules.lifetime }
        }
        if fetched, messages.isEmpty, load.stateKey == "st.ready" { load = .empty(Copy("txt.chat.empty")) }
        await refresh(signal: pendingSignal)
    }
    func refresh(signal: Bool = false, force: Bool = false) async {
        guard visible else { return }
        if signal { pendingSignal = true }
        guard !fetching else { return }
        let tick = clock.monotonic()
        guard force || lastFetch == nil || tick - lastFetch! >= (pendingSignal ? MapRules.signalInterval : MapRules.refresh) else { return }
        let updateLevels = pendingSignal
        pendingSignal = false; lastFetch = tick; fetching = true
        let id = generation
        defer { fetching = false }
        do {
            if let serverNow {
                let date = try await serverNow()
                guard visible, id == generation else { return }
                now = date; serverAnchor = (date, clock.monotonic())
            }
            var response = try await api("chat_list", [:])
            guard visible, id == generation else { return }
            var latest = try decode(response)
            // すでに読んだ範囲も再検証し、削除・ブロックで消えた行を残さない。
            if let boundary = messages.first {
                while response["has_more"].bool, let oldest = latest.first, Self.ordered(boundary, oldest) {
                    response = try await api("chat_list", ["before": oldest.cursor])
                    guard visible, id == generation else { return }
                    let page = try decode(response)
                    guard let next = page.first, Self.ordered(next, oldest) else { throw ClientFailure.invalidResponse }
                    latest = Self.unique(page + latest)
                }
            }
            guard visible, id == generation else { return }
            let oldIDs = Set(messages.map(\.id))
            let added = latest.contains { !oldIDs.contains($0.id) }
            messages = latest
            hasMore = response["has_more"].bool
            fetched = true
            if added {
                if readingHistory { newMessages = true } else { jumpRevision = UUID() }
            }
            load = messages.isEmpty ? .empty(Copy("txt.chat.empty")) : .ready(true); readNotice = nil
            if updateLevels { try await updateVisibleLevels(generation: id) }
            await loadImages()
        } catch {
            guard visible, id == generation else { return }
            load.failed(); readNotice = MapPresentation.readFailure(error)
        }
    }
    func loadOlder() async {
        guard visible, hasMore, !fetching, let oldest = messages.first else { return }
        fetching = true; let id = generation; defer { fetching = false }
        do {
            let result = try await api("chat_list", ["before": oldest.cursor])
            let older = try decode(result)
            guard visible, id == generation else { return }
            messages = Self.unique(older + messages); hasMore = result["has_more"].bool
            load = .ready(true); readNotice = nil; await loadImages()
        } catch { if visible, id == generation { load.failed(); readNotice = MapPresentation.readFailure(error) } }
    }
    private func decode(_ response: JSONValue) throws -> [ChatMessage] {
        guard case .array(let values) = response["messages"], case .bool = response["has_more"] else { throw ClientFailure.invalidResponse }
        let rows = values.compactMap(ChatMessage.init)
        guard rows.count == values.count else { throw ClientFailure.invalidResponse }
        return Self.unique(rows.filter { now.timeIntervalSince($0.created) < ChatRules.lifetime })
    }
    static func ordered(_ a: ChatMessage, _ b: ChatMessage) -> Bool { a.created == b.created ? a.id < b.id : a.created < b.created }
    static func unique(_ rows: [ChatMessage]) -> [ChatMessage] {
        var result: [String: ChatMessage] = [:]
        for row in rows { result[row.id] = row }
        return result.values.sorted(by: ordered)
    }
    private func updateVisibleLevels(generation id: UUID) async throws {
        let authors = visibleAuthors.sorted()
        for start in stride(from: 0, to: authors.count, by: ChatRules.levelBatch) {
            let batch = Array(authors[start..<min(authors.count, start + ChatRules.levelBatch)])
            let result = try await api("chat_levels", ["author_ids": .array(batch.map(JSONValue.string))])
            guard case .array(let levels) = result["levels"] else { throw ClientFailure.invalidResponse }
            guard visible, id == generation else { return }
            for index in messages.indices where batch.contains(messages[index].author["id"].string ?? "") {
                guard case .object(var fields) = messages[index].value else { continue }
                fields["level_since"] = levels.first { $0["id"] == messages[index].author["id"] }?["level_since"] ?? .null
                messages[index].value = .object(fields)
            }
        }
    }
    func search() async {
        let id = UUID(); searchGeneration = id
        selected.removeAll { !body.contains("@" + ($0["name"].string ?? "")) }
        guard let query else { candidates = []; return }
        do {
            let result = try await api("member_search", ["query": .string(query), "for": .string("mention")])
            guard id == searchGeneration, self.query == query else { return }
            candidates = result["people"].list; await loadImages()
        } catch { if id == searchGeneration { candidates = [] } }
    }
    func selectMention(_ person: JSONValue) {
        guard let name = person["name"].string, person["id"].string != nil, let at = body.lastIndex(of: "@") else { return }
        if !selected.contains(where: { $0["id"] == person["id"] }) {
            guard selected.count < ChatRules.mentionLimit else { mentionLimit = true; return }
            selected.append(person)
        }
        body.replaceSubrange(at..., with: "@" + name + " ")
        candidates = []; searchGeneration = UUID(); mentionLimit = false
    }
    func removeMention(_ person: JSONValue) { selected.removeAll { $0["id"] == person["id"] }; mentionLimit = false }
    func send() async {
        guard !sending, !writing else { return }
        error = nil; mentionLimit = false
        guard !offline() else { error = Copy("txt.common.offline_write"); return }
        guard !restricted else { rejectedRestrictionUntil = restrictedUntil(); error = restrictionCopy; return }
        let payload: [String: JSONValue] = ["body": .string(body.trimmingCharacters(in: .whitespacesAndNewlines)),
            "mentions": .array(selected.filter { body.contains("@" + ($0["name"].string ?? "")) }.map { $0["id"] })]
        let original = body; sending = true; defer { sending = false }
        do {
            let result = try await submit(payload)
            guard let message = ChatMessage(result) else { throw ClientFailure.invalidResponse }
            messages = Self.unique(messages + [message]); load = .ready(true)
            if body == original { body = ""; selected = []; candidates = [] }
            if readingHistory { newMessages = true } else { jumpRevision = UUID() }
        } catch { await writeFailure(error) }
    }
    func delete(_ message: ChatMessage) async {
        guard message.mine, !message.arrival, !writing else { return }
        guard !offline() else { error = Copy("txt.common.offline_write"); return }
        writing = true; defer { writing = false }
        do {
            let result = try await api("chat_delete", ["id": .string(message.id)])
            guard result["deleted"].bool else { throw ClientFailure.invalidResponse }
            generation = UUID(); pendingSignal = true
            messages.removeAll { $0.id == message.id }
            load = messages.isEmpty ? .empty(Copy("txt.chat.empty")) : .ready(true); error = nil
        } catch { await writeFailure(error) }
    }
    func requestBlock(_ message: ChatMessage) { if !message.mine { blockTarget = message.author["id"].string } }
    func cancelBlock() { blockTarget = nil }
    func confirmBlock() async {
        guard let target = blockTarget, !writing else { return }
        blockTarget = nil
        guard !offline() else { error = Copy("txt.common.offline_write"); return }
        writing = true; defer { writing = false }
        do {
            let result = try await api("block_set", ["id": .string(target), "blocked": .bool(true)])
            guard result["blocked"].bool else { throw ClientFailure.invalidResponse }
            generation = UUID(); pendingSignal = true
            messages.removeAll { $0.author["id"] == .string(target) }
            candidates.removeAll { $0["id"] == .string(target) }; selected.removeAll { $0["id"] == .string(target) }
            await refresh(force: true)
        } catch { await writeFailure(error) }
    }
    private func writeFailure(_ failure: Error) async {
        if (failure as? APIError)?.word == "posting_restricted" { await refreshAccount(); rejectedRestrictionUntil = restrictedUntil(); error = restrictionCopy }
        else { error = OnboardingPresentation.failure(failure, screen: .home) }
    }
    func loadImages() async {
        guard let fetchImage else { return }
        let id = generation
        let paths = Set((messages.map(\.author) + candidates + selected).compactMap { $0.storageImage() })
        images = images.filter { paths.contains($0.key) }
        for path in paths where images[path] == nil {
            guard visible, id == generation else { return }
            guard let data = try? await fetchImage(path), let image = UIImage(data: data), id == generation else { continue }
            images[path] = image
        }
    }
}

// 文言表の書式キーを受け取り、サーバーの日時データを表示する。
@MainActor enum ChatDate {
    private static var formatters: [String: DateFormatter] = [:]
    private static var cachedTimeZone: TimeZone?
    private static var cachedCalendar: Calendar.Identifier?

    static func text(_ date: Date, key: String, now: Date) -> String {
        let calendar = Calendar.current
        let format = key == "txt.format.time" ? "HH:mm" :
            calendar.component(.year, from: date) == calendar.component(.year, from: now) ? "M/d HH:mm" : "yyyy/M/d HH:mm"
        let timeZone = TimeZone.current
        // 端末の時刻帯や暦が変わったら、次の表示で新しい書式を使う。
        if cachedTimeZone != timeZone || cachedCalendar != calendar.identifier {
            formatters.removeAll()
            cachedTimeZone = timeZone
            cachedCalendar = calendar.identifier
        }
        let formatter: DateFormatter
        if let existing = formatters[format] { formatter = existing }
        else {
            let created = DateFormatter()
            created.locale = Locale(identifier: "ja_JP")
            created.timeZone = timeZone
            created.dateFormat = format
            formatters[format] = created
            formatter = created
        }
        return formatter.string(from: date)
    }
}
