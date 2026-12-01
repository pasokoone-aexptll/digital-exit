import Foundation
import CryptoKit

struct PendingCommand: Codable, Sendable, Equatable {
    let id: UUID
    let kind: CommandKind
    let body: [String: JSONValue]
    let acceptUntil: Date
}

enum CommandKind: String, Codable, Sendable, CaseIterable {
    case inviteCreate = "invite_create", chatSend = "chat_send", pinCreate = "pin_create", pinEdit = "pin_edit"
    case pinDelete = "pin_delete", pinAttend = "pin_attend", stickerCreate = "sticker_create"
}

// 生の観測位置を受け取るフィールドを持たない。
struct IntentRecord: Codable, Sendable, Equatable {
    struct Exit: Codable, Sendable, Equatable { var visit: UUID; var reason: String }
    struct ModeChange: Codable, Sendable, Equatable { var ghost: Bool; var request: UUID; var version: Int }
    struct UnsentPresence: Codable, Sendable, Equatable { var gridX: Double; var gridY: Double; var observedAt: Date; var accuracy: Double }
    var attempt: UUID?
    var visit: UUID?
    var lastObservationNumber: Int?
    var exit: Exit?
    var modeChange: ModeChange?
    var ghost: Bool = false
    var modeVersion: Int?
    var commands: [PendingCommand] = []
    var unsentPresence: UnsentPresence?
    var stickerID: String?
}

actor IntentStore {
    nonisolated let file: URL
    static let writeOptions: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
    private var active = true
    init(directory: URL, endpoint: URL, sessionID: UUID) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        let identity = endpoint.absoluteString + "\n" + sessionID.uuidString.lowercased()
        let name = SHA256.hash(data: Data(identity.utf8)).map { String(format: "%02x", $0) }.joined()
        file = directory.appendingPathComponent(name + ".json")
    }
    static func applicationDirectory() throws -> URL {
        try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appendingPathComponent("Intent", isDirectory: true)
    }
    func read() throws -> IntentRecord {
        guard active else { throw ClientFailure.staleSession }
        guard FileManager.default.fileExists(atPath: file.path) else { return IntentRecord() }
        return try JSONDecoder().decode(IntentRecord.self, from: Data(contentsOf: file))
    }
    func replace(_ record: IntentRecord) throws {
        guard active else { throw ClientFailure.staleSession }
        try JSONEncoder().encode(record).write(to: file, options: Self.writeOptions)
        var url = file
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        try url.setResourceValues(values)
    }
    func update(_ change: @Sendable (inout IntentRecord) -> Void) throws {
        var record = try read(); change(&record); try replace(record)
    }
    func nextObservation(visit: UUID) throws -> Int {
        var record = try read()
        guard record.exit == nil else { throw ClientFailure.busy }
        let sequence = (record.lastObservationNumber ?? 0) + 1
        record.visit = visit; record.lastObservationNumber = sequence
        try replace(record); return sequence
    }
    func save(_ command: PendingCommand) throws {
        var record = try read()
        record.commands.removeAll { $0.id == command.id }
        record.commands.append(command)
        try replace(record)
    }
    func removeCommand(_ id: UUID) throws {
        var record = try read(); record.commands.removeAll { $0.id == id }; try replace(record)
    }
    func erase() throws {
        if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
        active = false
    }
}

// 写真処理の呼び出し元はこの専用の場所を使い、送信完了時に remove を呼ぶ。
struct TemporaryPhotos {
    let directory: URL
    static var application: Self {
        Self(directory: FileManager.default.temporaryDirectory.appendingPathComponent("ProcessedPhotos", isDirectory: true))
    }
    func cleanup() throws {
        if FileManager.default.fileExists(atPath: directory.path) { try FileManager.default.removeItem(at: directory) }
    }
    func remove(_ file: URL) throws {
        guard file.deletingLastPathComponent().standardizedFileURL == directory.standardizedFileURL else { throw ClientFailure.storage }
        if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
    }
}
