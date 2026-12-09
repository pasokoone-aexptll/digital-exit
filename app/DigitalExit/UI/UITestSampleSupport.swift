#if DEBUG
import Foundation

// UIテストの合成Samplesだけで使用する。通常起動の時計は変えない。
enum UITestSampleSupport {
    static var fixedNow: Date? {
        guard ProcessInfo.processInfo.arguments.contains("--ui-testing"),
              let value = ProcessInfo.processInfo.environment["DX_UI_TEST_NOW"] else { return nil }
        return ISO8601DateFormatter().date(from: value)
    }
    static var clock: ClockSource {
        guard let now = fixedNow else { return .continuous }
        // 表示時刻だけ固定し、待ち時間の計測は止めない。
        return ClockSource(monotonic: ClockSource.continuous.monotonic, wall: { now })
    }
}
#endif
