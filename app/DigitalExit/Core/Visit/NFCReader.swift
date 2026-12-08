import CoreNFC
import Foundation
import UserNotifications

enum NFCReadResult: Sendable, Equatable { case sticker(String), canceled, failed }
@MainActor protocol NFCReading {
    func read() async -> NFCReadResult
    func cancel()
    // 読めたあとも iOS の読み取りの画面を開いておき、入街の結果が出たら閉じる（成功は画面に出してから閉じる）。
    func complete(success: Bool)
}
extension NFCReading { func complete(success: Bool) {} }

// NDEF の解釈は OS から分離し、レコードの個数を含めて検証する。
struct StickerRecord: Sendable {
    let wellKnown: Bool
    let type: Data
    let payload: Data
    static let identifierLength = 16
    static func identifier(_ records: [Self]) -> String? {
        guard records.count == 1, let record = records.first, record.wellKnown,
              record.type == Data([0x54]), record.payload.starts(with: [0x02, 0x65, 0x6e]),
              let text = String(data: record.payload.dropFirst(3), encoding: .utf8),
              text.hasPrefix("DX1-"), text.utf8.count == 4 + identifierLength,
              text.utf8.dropFirst(4).allSatisfy({ (48...57).contains($0) || (65...90).contains($0) }) else { return nil }
        return text
    }
}

@MainActor final class PhoneNFCReader: NSObject, NFCReading, @preconcurrency NFCTagReaderSessionDelegate {
    private var session: NFCTagReaderSession?
    private var processing = false
    private var generation = UUID()
    private var waiter: CheckedContinuation<NFCReadResult, Never>?
    // 読めたあと、入街の結果が出るまで開いておく読み取りの画面。
    private var openSession: NFCTagReaderSession?
    func read() async -> NFCReadResult {
        guard waiter == nil, NFCTagReaderSession.readingAvailable else { return .failed }
        return await withCheckedContinuation { continuation in
            waiter = continuation; processing = false; generation = UUID()
            guard let reader = NFCTagReaderSession(pollingOption: .iso14443, delegate: self, queue: .main) else {
                finish(.failed); return
            }
            reader.alertMessage = NSLocalizedString("txt.entry.nfc_prompt", comment: "")
            session = reader; reader.begin()
        }
    }
    func cancel() { finish(.canceled); complete(success: false) }
    func complete(success: Bool) {
        guard let reader = openSession else { return }
        openSession = nil
        if success { reader.alertMessage = NSLocalizedString("txt.entry.success", comment: "") }
        reader.invalidate()
    }
    private func finish(_ result: NFCReadResult) {
        let continuation = waiter; waiter = nil
        let reader = session; session = nil
        if case .sticker = result, let reader {
            reader.alertMessage = NSLocalizedString("txt.entry.reading", comment: "")
            openSession = reader
        } else { reader?.invalidate() }
        continuation?.resume(returning: result)
    }
    func tagReaderSession(_ session: NFCTagReaderSession, didInvalidateWithError error: any Error) {
        guard self.session === session else { return }
        finish(Self.result(for: error))
    }
    static func result(for error: any Error) -> NFCReadResult {
        (error as? NFCReaderError)?.code == .readerSessionInvalidationErrorUserCanceled ? .canceled : .failed
    }
    func tagReaderSessionDidBecomeActive(_ session: NFCTagReaderSession) {}
    func tagReaderSession(_ session: NFCTagReaderSession, didDetect tags: [NFCTag]) {
        guard self.session === session, !processing else { return }
        guard tags.count == 1, let tag = tags.first else { session.restartPolling(); return }
        guard let connectedTag = PhoneStickerTag(tag) else { finish(.failed); return }
        processing = true
        let generation = self.generation
        session.connect(to: tag) { [weak self] error in
            Task { @MainActor in
                guard let self, self.session != nil, self.generation == generation else { return }
                if error != nil { self.finish(.failed); return }
                do {
                    let records = try await connectedTag.read()
                    guard self.session != nil, self.generation == generation else { return }
                    guard let id = StickerRecord.identifier(records) else { self.finish(.failed); return }
                    self.finish(.sticker(id))
                } catch {
                    guard self.session != nil, self.generation == generation else { return }
                    self.finish(.failed)
                }
            }
        }
    }
}

enum ExitNotification {
    @MainActor static func post(key: String) {
        Task {
            try? await deliver(key: key, permitted: {
                let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
                return [.authorized, .provisional, .ephemeral].contains(status)
            }, enqueue: { try await UNUserNotificationCenter.current().add($0) })
        }
    }
    @MainActor static func deliver(key: String, permitted: () async -> Bool,
                                  enqueue: (UNNotificationRequest) async throws -> Void) async throws {
        guard await permitted() else { return }
        let content = UNMutableNotificationContent()
        content.body = NSLocalizedString(key, comment: "")
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        try await enqueue(request)
    }
}
