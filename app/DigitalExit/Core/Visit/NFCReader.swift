import CoreNFC
import Foundation
import UserNotifications

enum NFCReadResult: Sendable, Equatable { case sticker(String), canceled, failed }
@MainActor protocol NFCReading { func read() async -> NFCReadResult; func cancel() }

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

@MainActor final class PhoneNFCReader: NSObject, NFCReading, @preconcurrency NFCNDEFReaderSessionDelegate {
    private var session: NFCNDEFReaderSession?
    private var waiter: CheckedContinuation<NFCReadResult, Never>?
    func read() async -> NFCReadResult {
        guard waiter == nil, NFCNDEFReaderSession.readingAvailable else { return .failed }
        return await withCheckedContinuation { continuation in
            waiter = continuation
            let reader = NFCNDEFReaderSession(delegate: self, queue: .main, invalidateAfterFirstRead: false)
            reader.alertMessage = NSLocalizedString("txt.entry.nfc_prompt", comment: "")
            session = reader; reader.begin()
        }
    }
    func cancel() { finish(.canceled) }
    private func finish(_ result: NFCReadResult) {
        let continuation = waiter; waiter = nil
        let reader = session; session = nil
        reader?.invalidate(); continuation?.resume(returning: result)
    }
    func readerSession(_ session: NFCNDEFReaderSession, didInvalidateWithError error: any Error) {
        guard self.session === session else { return }
        finish(Self.result(for: error))
    }
    static func result(for error: any Error) -> NFCReadResult {
        (error as? NFCReaderError)?.code == .readerSessionInvalidationErrorUserCanceled ? .canceled : .failed
    }
    func readerSession(_ session: NFCNDEFReaderSession, didDetectNDEFs messages: [NFCNDEFMessage]) {
        guard self.session === session else { return }
        let records = messages.flatMap(\.records).map {
            StickerRecord(wellKnown: $0.typeNameFormat == .nfcWellKnown, type: $0.type, payload: $0.payload)
        }
        guard messages.count == 1, let id = StickerRecord.identifier(records) else { finish(.failed); return }
        finish(.sticker(id))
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
