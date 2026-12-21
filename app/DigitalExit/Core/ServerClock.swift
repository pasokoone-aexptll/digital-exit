import Foundation
import Synchronization

struct ClockSource: Sendable {
    let monotonic: @Sendable () -> TimeInterval
    let wall: @Sendable () -> Date
    static let continuous: Self = {
        let clock = ContinuousClock()
        let origin = clock.now
        return Self(monotonic: {
            let c = origin.duration(to: clock.now).components
            return Double(c.seconds) + Double(c.attoseconds) / 1e18
        }, wall: { Date() })
    }()
}

actor ServerClock {
    private struct Anchor { let server: Date; let tick: TimeInterval; let wall: Date }
    private let source: ClockSource
    private var anchor: Anchor?
    private var retryDelay = DeviceRules.retryInitial
    private var revision = UUID()
    init(source: ClockSource = .continuous) { self.source = source }
    func invalidate() { anchor = nil; revision = UUID() }
    func needsSynchronization() -> Bool {
        guard let anchor else { return true }
        let elapsed = source.monotonic() - anchor.tick
        return elapsed < 0 || elapsed >= DeviceRules.clockInterval || abs(source.wall().timeIntervalSince(anchor.wall) - elapsed) >= DeviceRules.clockDrift
    }
    func now() throws -> Date {
        guard let anchor, !needsSynchronization() else { throw ClientFailure.offline }
        return anchor.server.addingTimeInterval(source.monotonic() - anchor.tick)
    }
    // 入街・観測を始める呼び出し元は必ずこの完了を待つ。
    func synchronize(using api: any StreetCalling, connection: ConnectionState) async throws {
        let expected = revision
        var best: (TimeInterval, Anchor)?
        for _ in 0..<DeviceRules.clockSamples {
            let start = source.monotonic()
            do {
                let value = try await api.call("time", payload: [:])
                let end = source.monotonic()
                let elapsed = end - start
                guard elapsed >= 0, elapsed <= DeviceRules.maximumRoundTrip,
                      let server = Self.date(value["server_time"]) else { continue }
                if best == nil || elapsed < best!.0 {
                    best = (elapsed, Anchor(server: server.addingTimeInterval(elapsed / 2), tick: end, wall: source.wall()))
                }
            } catch { if error as? ClientFailure == .staleSession { throw error } }
        }
        guard revision == expected else { throw ClientFailure.staleSession }
        guard let best else {
            anchor = nil
            await MainActor.run { connection.offline = true }
            throw ClientFailure.offline
        }
        anchor = best.1; retryDelay = DeviceRules.retryInitial
        await MainActor.run { connection.offline = false }
    }
    // 再開側が保持する Task を取り消すと、再試行も止まる。操作の受付は再送しない。
    func waitUntilSynchronized(using api: any StreetCalling, connection: ConnectionState,
                               sleep: @Sendable (TimeInterval) async throws -> Void = { seconds in
                                   try await Task.sleep(for: .seconds(seconds))
                               }) async throws {
        while true {
            try Task.checkCancellation()
            do {
                try await synchronize(using: api, connection: connection)
                return
            } catch {
                try Task.checkCancellation()
                if error as? ClientFailure == .staleSession { throw error }
                try await sleep(nextRetryDelay())
            }
        }
    }
    func nextRetryDelay() -> TimeInterval {
        defer { retryDelay = min(retryDelay * 2, DeviceRules.retryMaximum) }
        return retryDelay
    }
    // 地図・PIN・お知らせの期限判定で共用する。解析器をロックの外に出さない。
    private static let dateParser = Mutex<ISO8601DateFormatter>({
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }())

    static func date(_ value: JSONValue) -> Date? {
        guard let text = value.string else { return nil }
        return dateParser.withLock { $0.date(from: text) }
    }
}
