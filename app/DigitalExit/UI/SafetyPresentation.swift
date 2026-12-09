import SwiftUI
import Observation

enum ReportRules {
    static let descriptionMaximum = 1000
    static func valid(_ text: String) -> Bool {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.unicodeScalars.count <= descriptionMaximum && !value.unicodeScalars.contains {
            CharacterSet.controlCharacters.contains($0) && $0 != "\n" && $0 != "\t"
        }
    }
}
struct ReportTarget: Equatable {
    let kind: String
    let id: String
    var image: StorageImage? { path.map { StorageImage(bucket: kind == "street_icon" ? "street-icons" : "avatars", path: $0, version: version.string) } }
    var version: JSONValue = .null
    var body = ""
    var path: String?
    static func message(_ message: ChatMessage) -> Self? {
        guard !message.mine, !message.arrival else { return nil }
        return Self(kind: "message", id: message.id, body: message.value["body"].string ?? "")
    }
    static func pin(_ pin: PinRecord) -> Self? {
        guard !pin.mine else { return nil }
        return Self(kind: "pin", id: pin.id, body: pin.body)
    }
    static func avatar(_ person: JSONValue) -> Self? {
        guard let id = person["id"].string, let path = person["avatar_path"].string, person["avatar_version"] != .null else { return nil }
        return Self(kind: "avatar", id: id, version: person["avatar_version"], path: path)
    }
    static func icon(_ member: JSONValue) -> Self? {
        guard let id = member["icon_id"].string else { return nil }
        return Self(kind: "street_icon", id: id, version: member["icon_version"], path: member["icon_path"].string)
    }
    var payload: [String: JSONValue] {
        var value: [String: JSONValue] = ["target_kind": .string(kind), "target_id": .string(id)]
        if kind == "avatar" || kind == "street_icon" { value["version"] = version }
        return value
    }
}

@MainActor @Observable final class SafetyPresentation {
    var personID: String?
    var person: LoadPresentation<JSONValue> = .loading
    var gone = false
    var target: ReportTarget?
    var reason: String?
    var description = ""
    var reportState: String?
    var message: Copy?
    var blocks: LoadPresentation<JSONValue> = .loading
    var results: LoadPresentation<JSONValue> = .loading
    var query = ""
    // 候補の一覧から選んだ人（選ぶと、その人をブロックする画面へ滑って移る。オーナーの指示 2026-12-09）。
    var blockSelected: JSONValue?
    var confirmation: (id: String, blocked: Bool)?
    var busy = false
    var images: [StorageImage: UIImage] = [:]
    var fetchImage: (StorageImage) async throws -> Data = { _ in throw ClientFailure.invalidResponse }
    var changed: () async -> Void = {}
    let offline: () -> Bool
    let api: (String, [String: JSONValue]) async throws -> JSONValue
    let selfID: () -> String?
    private var personRevision = UUID()
    private var searchRevision = UUID()
    private var reportRevision = UUID()
    init(offline: @escaping () -> Bool, selfID: @escaping () -> String? = { nil }, api: @escaping (String, [String: JSONValue]) async throws -> JSONValue) {
        self.offline = offline; self.selfID = selfID; self.api = api
    }
    func openPerson(_ value: JSONValue) {
        guard let id = value["id"].string, id.lowercased() != selfID()?.lowercased() else { return }
        personRevision = UUID(); personID = id; person = .loading; gone = false; message = nil
    }
    func closePerson() { personRevision = UUID(); personID = nil; confirmation = nil }
    func refreshPerson() async {
        guard let id = personID else { return }
        let revision = personRevision
        do {
            let value = try await api("profile_view", ["id": .string(id)])
            guard revision == personRevision else { return }
            person = .ready(value); gone = false
            await image(value["person"].storageImage())
        } catch {
            guard revision == personRevision else { return }
            if (error as? APIError)?.word == "not_found" { gone = true; person = .empty(Copy("txt.person.gone")) }
            else { person.failed() }
        }
    }
    static func blockListName(_ person: JSONValue) -> String {
        person["withdrawn"].bool ? Copy("txt.common.withdrawn_person").text : (person["name"].string ?? "")
    }
    // 打った字で1人に絞れても、すぐには移らない。候補の一覧で人を押したときだけ。
    var blockSearchPerson: JSONValue? { blockSelected }
    var blockSuggestions: [JSONValue] {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        return results.value?["people"].list ?? []
    }
    func chooseBlockResult(_ person: JSONValue) { guard !busy else { return }; message = nil; blockSelected = person }
    func closeBlockResult() { blockSelected = nil; confirmation = nil }
    var blocksLoad: LoadPresentation<JSONValue> {
        if blocks.stateKey == "st.ready", blocks.value?["people"].list.isEmpty == true { return .empty(Copy("txt.block.list_empty")) }
        return blocks
    }
    func refreshBlocks() async {
        do {
            let value = try await api("block_list", [:]); blocks = .ready(value)
            for person in value["people"].list { await image(person.storageImage()) }
        } catch { blocks.failed() }
    }
    func search() async {
        let revision = UUID(); searchRevision = revision
        var text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("@") { text.removeFirst() }
        do {
            let value = try await api("member_search", ["query": .string(text), "for": .string("block")])
            guard revision == searchRevision else { return }; results = .ready(value)
            for person in value["people"].list { await image(person.storageImage()) }
        } catch { if revision == searchRevision { results.failed() } }
    }
    func image(_ path: StorageImage?) async {
        guard let path, images[path] == nil else { return }
        if let data = try? await fetchImage(path) { images[path] = UIImage(data: data) }
    }
    func askBlock(id: String, blocked: Bool) { guard !busy, id.lowercased() != selfID()?.lowercased() else { return }; message = nil; confirmation = (id, blocked) }
    func cancelBlock() { confirmation = nil }
    func confirmBlock() async {
        guard !busy, let request = confirmation else { return }; confirmation = nil
        guard !offline() else { message = Copy("txt.common.offline_write"); return }
        busy = true; defer { busy = false }
        do {
            let value = try await api("block_set", ["id": .string(request.id), "blocked": .bool(request.blocked)])
            guard value["blocked"] == .bool(request.blocked) else { throw ClientFailure.invalidResponse }
            if personID == request.id, case .object(var p) = person.value { p["blocked_by_me"] = value["blocked"]; person = .ready(.object(p)) }
            // 検索から選んでブロックしたら、Block settings の一覧へ戻る。
            if request.blocked, blockSelected?["id"].string == request.id { blockSelected = nil; query = "" }
            await refreshBlocks(); await changed()
        } catch { message = OnboardingPresentation.failure(error, screen: .home) }
    }
    func openReport(_ next: ReportTarget?) {
        guard let next else { return }
        reportRevision = UUID(); target = next; reason = nil; description = ""; reportState = nil; message = nil
    }
    func closeReport() { reportRevision = UUID(); target = nil; description = ""; reason = nil; reportState = nil; message = nil }
    var canSend: Bool { !busy && reason != nil && ReportRules.valid(description) && reportState != "sent" }
    func sendReport() async {
        guard canSend, let target, let reason else { return }
        guard !offline() else { reportState = "failed"; message = Copy("txt.common.offline_write"); return }
        var payload = target.payload; payload["reason"] = .string(reason); payload["description"] = .string(description)
        let revision = reportRevision
        busy = true; defer { busy = false }
        do {
            let value = try await api("report_create", payload)
            guard revision == reportRevision else { return }
            guard value["id"].string != nil else { throw ClientFailure.invalidResponse }
            reportState = "sent"; message = Copy("txt.report.sent")
        } catch {
            guard revision == reportRevision else { return }
            let word = (error as? APIError)?.word
            reportState = word == "rate_limited" ? "rate_limited" : "failed"
            if word == "rate_limited" { message = Copy("txt.common.rate_limited") }
            else if word == "not_found" || word == "invalid_input" { message = OnboardingPresentation.failure(error, screen: .home) }
            else { message = Copy(error as? ClientFailure == .offline ? "txt.common.offline_write" : "txt.report.failed") }
        }
    }
}

private struct SafetyKey: EnvironmentKey { static let defaultValue: SafetyPresentation? = nil }
extension EnvironmentValues {
    var safety: SafetyPresentation? { get { self[SafetyKey.self] } set { self[SafetyKey.self] = newValue } }
}
