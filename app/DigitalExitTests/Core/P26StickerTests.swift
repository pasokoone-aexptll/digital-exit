import Foundation
import CoreNFC
import Testing
@testable import DigitalExit

@MainActor final class FakeStickerTag: StickerTag, NFCWriting {
    var mode: NFCNDEFStatus = .readWrite
    var records: [StickerRecord] = []
    var mismatch = false
    var failure: String?
    var events: [String] = []
    var beforeWrite: (() async throws -> Void)?
    func status() async throws -> NFCNDEFStatus { events.append("status"); return mode }
    func read() async throws -> [StickerRecord] {
        events.append("read")
        if failure == "read" { throw StickerWriteFailure.failed }
        return mismatch ? [.text("DX1-" + String(repeating: "B", count: StickerRecord.identifierLength))] : records
    }
    func write(_ record: StickerRecord) async throws {
        events.append("write")
        if failure == "write" { throw StickerWriteFailure.failed }
        records = [record]
    }
    func lock() async throws {
        events.append("lock")
        if failure == "lock" { throw StickerWriteFailure.failed }
        mode = .readOnly
    }
    func write(id: String) async throws {
        try await beforeWrite?()
        try await StickerWriting.perform(id: id, tag: self)
    }
    func cancel() {}
}
actor StickerAPI: StreetCalling {
    var failed = false
    var payloads: [[String: JSONValue]] = []
    let row: JSONValue
    init(_ row: JSONValue) { self.row = row }
    func fail(_ value: Bool) { failed = value }
    func call(_ op: String, payload: [String: JSONValue]) async throws -> JSONValue {
        if op == "op_stickers" { return .object(["stickers": .array([row])]) }
        payloads.append(payload)
        if failed { throw ClientFailure.offline }
        guard case .object(var result) = row else { throw ClientFailure.invalidResponse }
        result["state"] = .string("verified_locked")
        return .object(result)
    }
}

@MainActor struct P26StickerTests {
    static let identifier = "DX1-" + String(repeating: "A", count: StickerRecord.identifierLength)
    func row() -> JSONValue { .object(["id": .id(UUID()), "sticker_id": .string(Self.identifier), "name": .string("test 1"), "state": .string("registered")]) }
    func store() throws -> IntentStore {
        try IntentStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), endpoint: URL(string: "https://example.invalid")!, sessionID: UUID())
    }
    @Test func matchingWritesReadsThenLocks() async throws {
        let tag = FakeStickerTag()
        try await StickerWriting.perform(id: Self.identifier, tag: tag)
        #expect(tag.events == ["status", "write", "read", "lock"])
        #expect(tag.records.count == 1)
        #expect(tag.records[0].type == Data([0x54]))
        #expect(tag.records[0].payload == Data([2, 101, 110]) + Data(Self.identifier.utf8))
        #expect(tag.mode == .readOnly)
    }
    @Test func mismatchDoesNotLockOrReport() async throws {
        let row = row(), tag = FakeStickerTag(), store = try store()
        defer { try? FileManager.default.removeItem(at: store.file.deletingLastPathComponent()) }
        tag.mismatch = true
        let api = StickerAPI(row)
        let tested = StickerWriter(api: api, store: store, nfc: tag)
        await tested.write(try OperatorSticker(row))
        #expect(tested.messageKey == "txt.op.write_mismatch")
        #expect(!tag.events.contains("lock"))
        #expect(await api.payloads.isEmpty)
    }
    @Test func lockedSameReportsWithoutRecord() async throws {
        let row = row(), tag = FakeStickerTag(), store = try store()
        defer { try? FileManager.default.removeItem(at: store.file.deletingLastPathComponent()) }
        tag.mode = .readOnly; tag.records = [.text(Self.identifier)]
        let api = StickerAPI(row)
        let tested = StickerWriter(api: api, store: store, nfc: tag)
        await tested.write(try OperatorSticker(row))
        #expect(tag.events == ["status", "read"])
        #expect(tested.messageKey == "txt.op.write_done")
        #expect(try await store.read().stickerID == nil)
        #expect(await api.payloads.count == 1)
    }
    @Test func lockedDifferentDoesNotReport() async throws {
        let row = row(), tag = FakeStickerTag(), store = try store()
        defer { try? FileManager.default.removeItem(at: store.file.deletingLastPathComponent()) }
        tag.mode = .readOnly; tag.records = [.text("DX1-" + String(repeating: "B", count: StickerRecord.identifierLength))]
        let api = StickerAPI(row)
        let writer = StickerWriter(api: api, store: store, nfc: tag)
        await writer.write(try OperatorSticker(row))
        #expect(tag.events == ["status", "read"])
        #expect(writer.messageKey == "txt.op.write_locked")
        #expect(await api.payloads.isEmpty)
    }
    @Test func failedReportRestoresAfterRecreation() async throws {
        let row = row(), tag = FakeStickerTag(), store = try store()
        defer { try? FileManager.default.removeItem(at: store.file.deletingLastPathComponent()) }
        tag.beforeWrite = { let saved = try await store.read(); #expect(saved.stickerID == Self.identifier) }
        let api = StickerAPI(row)
        await api.fail(true)
        await StickerWriter(api: api, store: store, nfc: tag).write(try OperatorSticker(row))
        #expect(try await store.read().stickerID == Self.identifier)
        #expect(tag.mode == .readOnly)
        tag.events = []; await api.fail(false)
        let writer = StickerWriter(api: api, store: store, nfc: tag)
        await writer.write(try OperatorSticker(row))
        #expect(tag.events == ["status", "read"])
        #expect(writer.messageKey == "txt.op.write_done")
        #expect(try await store.read().stickerID == nil)
        let payload = try #require(await api.payloads.last)
        #expect(payload["step"] == .string("verified_locked"))
        #expect(payload["id"] == row["id"])
        #expect(payload["reason"] == .string(NSLocalizedString("txt.op.write_reason", comment: "")))
    }
    @Test(arguments: ["write", "read", "lock"]) func hardwareFailureDoesNotReport(_ step: String) async throws {
        let row = row(), tag = FakeStickerTag(), store = try store()
        defer { try? FileManager.default.removeItem(at: store.file.deletingLastPathComponent()) }
        tag.failure = step
        let api = StickerAPI(row)
        let tested = StickerWriter(api: api, store: store, nfc: tag)
        await tested.write(try OperatorSticker(row))
        #expect(tested.messageKey == "txt.common.failed")
        #expect(await api.payloads.isEmpty)
        #expect(try await store.read().stickerID == Self.identifier)
    }
    @Test func invalidRecordAndUnsupportedTag() async throws {
        let tag = FakeStickerTag()
        await #expect(throws: ClientFailure.invalidResponse) { try await StickerWriting.perform(id: "invalid", tag: tag) }
        #expect(tag.events.isEmpty)
        tag.mode = .notSupported
        await #expect(throws: StickerWriteFailure.locked) { try await StickerWriting.perform(id: Self.identifier, tag: tag) }
        #expect(tag.events == ["status"])
    }
    @Test func persistenceFailurePreventsNFC() async throws {
        let row = row(), tag = FakeStickerTag(), store = try store()
        defer { try? FileManager.default.removeItem(at: store.file.deletingLastPathComponent()) }
        try await store.erase()
        let api = StickerAPI(row)
        let writer = StickerWriter(api: api, store: store, nfc: tag)
        await writer.write(try OperatorSticker(row))
        #expect(tag.events.isEmpty)
        #expect(await api.payloads.isEmpty)
    }
    @Test func extraRecordCannotRecover() async throws {
        let tag = FakeStickerTag()
        tag.mode = .readOnly
        tag.records = [.text(Self.identifier), .text(Self.identifier)]
        await #expect(throws: StickerWriteFailure.locked) { try await StickerWriting.perform(id: Self.identifier, tag: tag) }
        #expect(tag.events == ["status", "read"])
    }
    @Test func listAndInvalidation() async throws {
        let row = row(), tag = FakeStickerTag(), store = try store()
        defer { try? FileManager.default.removeItem(at: store.file.deletingLastPathComponent()) }
        let writer = StickerWriter(api: StickerAPI(row), store: store, nfc: tag)
        try await writer.refresh()
        #expect(writer.stickers.first?.name == "test 1")
        writer.invalidate()
        await writer.write(try OperatorSticker(row))
        #expect(tag.events.isEmpty)
        #expect(writer.stickers.isEmpty)
    }
}

struct P26IntegrationTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["P26_URL"] != nil)) @MainActor
    func reportsToLocalServer() async throws {
        let env = ProcessInfo.processInfo.environment
        let config = BackendConfiguration(url: URL(string: env["P26_URL"]!)!, publicKey: env["P26_KEY"]!)
        let transport = HTTPTransport(configuration: config)
        let auth = try AuthSession(transport: transport, store: TestCredentials())
        let session = try JSONDecoder().decode(JSONValue.self, from: Data(env["P26_SESSION"]!.utf8))
        try await auth.install(LoginCredentials.parse(session, review: false))
        let credentials = try #require(await auth.current())
        let api = StreetClient(transport: transport, auth: auth, connection: ConnectionState(), sessionID: credentials.sessionID)
        let store = try IntentStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), endpoint: config.url, sessionID: credentials.sessionID)
        defer { try? FileManager.default.removeItem(at: store.file.deletingLastPathComponent()) }
        let tag = FakeStickerTag()
        let tested = StickerWriter(api: api, store: store, nfc: tag)
        try await tested.refresh()
        let sticker = try #require(tested.stickers.first { $0.id.uuidString.lowercased() == env["P26_ID"] })
        #expect(sticker.state == "registered")
        await tested.write(sticker)
        #expect(tested.messageKey == "txt.op.write_done")
        try await tested.refresh()
        #expect(tested.stickers.first { $0.id == sticker.id }?.state == "verified_locked")
        #expect(try await store.read().stickerID == nil)
        tag.events = []
        await tested.write(sticker)
        #expect(tag.events == ["status", "read"])
        #expect(tested.messageKey == "txt.op.write_done")
    }
}
