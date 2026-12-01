import CoreNFC
import Foundation
import Observation

// 実物と偽物のどちらでも、同じ順序で1回の接続内に処理する。
@MainActor protocol StickerTag {
    func status() async throws -> NFCNDEFStatus
    func read() async throws -> [StickerRecord]
    func write(_ record: StickerRecord) async throws
    func lock() async throws
}
enum StickerWriteFailure: Error, Equatable { case mismatch, locked, failed, canceled }

extension StickerRecord {
    static func text(_ id: String) -> Self {
        Self(wellKnown: true, type: Data([0x54]), payload: Data([0x02, 0x65, 0x6e]) + Data(id.utf8))
    }
}

@MainActor enum StickerWriting {
    static func perform(id: String, tag: any StickerTag) async throws {
        let record = StickerRecord.text(id)
        guard StickerRecord.identifier([record]) == id else { throw ClientFailure.invalidResponse }
        switch try await tag.status() {
        case .readOnly:
            guard StickerRecord.identifier(try await tag.read()) == id else { throw StickerWriteFailure.locked }
        case .readWrite:
            try await tag.write(record)
            guard StickerRecord.identifier(try await tag.read()) == id else { throw StickerWriteFailure.mismatch }
            try await tag.lock()
        default: throw StickerWriteFailure.locked
        }
    }
}

@MainActor protocol NFCWriting {
    func write(id: String) async throws
    func cancel()
}

@MainActor final class PhoneStickerTag: StickerTag {
    let tag: any NFCNDEFTag
    init?(_ tag: NFCTag) {
        // ISO 14443 の Type 2・MIFARE ステッカーを NDEF として扱う。
        guard case .miFare(let ndef) = tag else { return nil }
        self.tag = ndef
    }
    func status() async throws -> NFCNDEFStatus {
        try await withCheckedThrowingContinuation { continuation in
            tag.queryNDEFStatus { status, _, error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume(returning: status) }
            }
        }
    }
    func read() async throws -> [StickerRecord] {
        try await withCheckedThrowingContinuation { continuation in
            tag.readNDEF { message, error in
                if let error { continuation.resume(throwing: error) }
                else if let message {
                    continuation.resume(returning: message.records.map {
                        StickerRecord(wellKnown: $0.typeNameFormat == .nfcWellKnown, type: $0.type, payload: $0.payload)
                    })
                } else { continuation.resume(throwing: StickerWriteFailure.failed) }
            }
        }
    }
    func write(_ record: StickerRecord) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            let payload = NFCNDEFPayload(format: .nfcWellKnown, type: record.type, identifier: Data(), payload: record.payload)
            tag.writeNDEF(NFCNDEFMessage(records: [payload])) { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
    }
    func lock() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            tag.writeLock { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
    }
}

@MainActor final class PhoneNFCWriter: NSObject, NFCWriting, @preconcurrency NFCTagReaderSessionDelegate {
    private var session: NFCTagReaderSession?
    private var waiter: CheckedContinuation<Void, any Error>?
    private var identifier: String?
    private var processing = false
    private var generation = UUID()
    func write(id: String) async throws {
        guard waiter == nil else { throw ClientFailure.busy }
        guard NFCTagReaderSession.readingAvailable else { throw StickerWriteFailure.failed }
        try await withCheckedThrowingContinuation { continuation in
            waiter = continuation; identifier = id; processing = false; generation = UUID()
            guard let reader = NFCTagReaderSession(pollingOption: .iso14443, delegate: self, queue: .main) else {
                finish(.failure(StickerWriteFailure.failed)); return
            }
            reader.alertMessage = NSLocalizedString("txt.op.write_guide", comment: "")
            session = reader; reader.begin()
        }
    }
    func cancel() { finish(.failure(StickerWriteFailure.canceled)) }
    private func finish(_ result: Result<Void, any Error>) {
        let continuation = waiter; waiter = nil; identifier = nil
        let reader = session; session = nil
        reader?.invalidate(); continuation?.resume(with: result)
    }
    func tagReaderSession(_ session: NFCTagReaderSession, didInvalidateWithError error: any Error) {
        guard self.session === session else { return }
        finish(.failure(PhoneNFCReader.result(for: error) == .canceled ? StickerWriteFailure.canceled : .failed))
    }
    func tagReaderSessionDidBecomeActive(_ session: NFCTagReaderSession) {}
    func tagReaderSession(_ session: NFCTagReaderSession, didDetect tags: [NFCTag]) {
        guard self.session === session, !processing, let id = identifier else { return }
        guard tags.count == 1, let tag = tags.first else { session.restartPolling(); return }
        processing = true
        let generation = self.generation
        guard let connectedTag = PhoneStickerTag(tag) else { finish(.failure(StickerWriteFailure.failed)); return }
        session.connect(to: tag) { [weak self] error in
            Task { @MainActor in
                guard let self, self.session != nil, self.generation == generation else { return }
                if error != nil { self.finish(.failure(StickerWriteFailure.failed)); return }
                do {
                    try await StickerWriting.perform(id: id, tag: connectedTag)
                    guard self.session != nil, self.generation == generation else { return }
                    self.finish(.success(()))
                } catch {
                    guard self.session != nil, self.generation == generation else { return }
                    self.finish(.failure(error))
                }
            }
        }
    }
}

struct OperatorSticker: Identifiable, Sendable {
    let id: UUID
    let stickerID: String
    let name: String
    let state: String
    init(_ value: JSONValue) throws {
        guard let id = value["id"].string.flatMap(UUID.init(uuidString:)),
              let stickerID = value["sticker_id"].string, StickerRecord.identifier([.text(stickerID)]) == stickerID,
              let name = value["name"].string, let state = value["state"].string else { throw ClientFailure.invalidResponse }
        self.id = id; self.stickerID = stickerID; self.name = name; self.state = state
    }
}

@MainActor @Observable final class StickerWriter {
    let api: any StreetCalling
    let store: IntentStore
    let nfc: any NFCWriting
    var stickers: [OperatorSticker] = []
    var busy = false
    var messageKey: String?
    private var active = true
    init(api: any StreetCalling, store: IntentStore, nfc: any NFCWriting) {
        self.api = api; self.store = store; self.nfc = nfc
    }
    func invalidate() { active = false; nfc.cancel(); stickers = [] }
    func refresh() async throws {
        let result = try await api.call("op_stickers", payload: [:])
        guard active else { throw ClientFailure.staleSession }
        guard case .array(let values) = result["stickers"] else { throw ClientFailure.invalidResponse }
        stickers = try values.map(OperatorSticker.init)
    }
    func write(_ sticker: OperatorSticker) async {
        guard active, !busy else { return }
        busy = true; messageKey = nil
        defer { busy = false }
        do {
            // 書き始める前に ID だけを保存する。位置や NFC の本文をログに出さない。
            try await store.update { $0.stickerID = sticker.stickerID }
            guard active else { throw ClientFailure.staleSession }
            try await nfc.write(id: sticker.stickerID)
            guard active else { throw ClientFailure.staleSession }
            let result = try await api.call("op_sticker_step", payload: ["id": .id(sticker.id),
                "step": .string("verified_locked"), "reason": .string(NSLocalizedString("txt.op.write_reason", comment: ""))])
            guard active else { throw ClientFailure.staleSession }
            guard result["id"] == .id(sticker.id), result["sticker_id"] == .string(sticker.stickerID),
                  ["verified_locked", "installed", "published"].contains(result["state"].string ?? "") else { throw ClientFailure.invalidResponse }
            try await store.update { if $0.stickerID == sticker.stickerID { $0.stickerID = nil } }
            messageKey = "txt.op.write_done"
        } catch StickerWriteFailure.mismatch { messageKey = "txt.op.write_mismatch" }
        catch StickerWriteFailure.locked { messageKey = "txt.op.write_locked" }
        catch StickerWriteFailure.canceled { messageKey = nil }
        catch { messageKey = "txt.common.failed" }
    }
}
