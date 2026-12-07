#if DEBUG
import SwiftUI
import Observation

// 数値だけを記録する。本文・氏名などは渡さない。記録箇所は各組が実装する。
@MainActor @Observable final class GestureTrace {
    static let shared = GestureTrace()
    private(set) var frames: [[String: Double]] = []
    static let maximumFrames = 2048
    var enabled: Bool { ProcessInfo.processInfo.arguments.contains("--ui-testing") }
    func reset() { frames.removeAll(keepingCapacity: true) }
    func record(_ values: [String: Double]) {
        guard enabled, frames.count < Self.maximumFrames,
              values.values.allSatisfy({ $0.isFinite }) else { return }
        frames.append(values)
    }
    var json: String {
        guard let data = try? JSONEncoder().encode(frames) else { return "[]" }
        return String(decoding: data, as: UTF8.self)
    }
}

// 各組のDebugルートのoverlayへ置く。D0では画面に取り付けない。
struct GestureTraceReadout: View {
    var body: some View {
        if GestureTrace.shared.enabled {
            Color.clear.frame(width: 1, height: 1)
                .accessibilityElement(children: .ignore)
                .accessibilityIdentifier("ui-test.gesture-trace")
                .accessibilityLabel("gesture-trace")
                .accessibilityValue(GestureTrace.shared.json)
                .allowsHitTesting(false)
        }
    }
}
#endif
